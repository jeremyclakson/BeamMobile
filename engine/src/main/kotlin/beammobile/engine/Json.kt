package beammobile.engine

/**
 * Tolerant JSON parser tailored for BeamNG .jbeam files.
 * Handles: // and /* */ comments, trailing commas, missing commas between members/elements,
 * single-quoted strings, BOM and bare words (e.g. FLT_MAX -> string).
 */
sealed class JVal
object JNull : JVal()
class JBool(val v: Boolean) : JVal()
class JNum(val v: Double) : JVal()
class JStr(val v: String) : JVal()
class JArr(val items: List<JVal>) : JVal()
class JObj(val map: LinkedHashMap<String, JVal> = LinkedHashMap()) : JVal() {
    operator fun get(key: String): JVal? = map[key]
}

val JVal?.obj: JObj? get() = this as? JObj
val JVal?.arr: JArr? get() = this as? JArr
fun JVal?.str(): String? = (this as? JStr)?.v
fun JVal?.num(): Double? = when (this) {
    is JNum -> v
    is JStr -> v.trim().toDoubleOrNull()
    else -> null
}
fun JVal?.bool(): Boolean? = when (this) {
    is JBool -> v
    is JNum -> v != 0.0
    else -> null
}

class LenientJson(private val s: String) {
    private var i = 0
    private val n = s.length

    fun parse(): JVal {
        skipWs()
        return parseValue()
    }

    private fun skipWs() {
        while (i < n) {
            val c = s[i]
            if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\uFEFF') {
                i++; continue
            }
            if (c == '/' && i + 1 < n) {
                val d = s[i + 1]
                if (d == '/') {
                    i += 2
                    while (i < n && s[i] != '\n') i++
                    continue
                }
                if (d == '*') {
                    i += 2
                    while (i + 1 < n && !(s[i] == '*' && s[i + 1] == '/')) i++
                    i = minOf(n, i + 2)
                    continue
                }
            }
            break
        }
    }

    private fun parseValue(): JVal {
        skipWs()
        if (i >= n) return JNull
        return when (val c = s[i]) {
            '{' -> parseObject()
            '[' -> parseArray()
            '"', '\'' -> JStr(parseString())
            else -> {
                if (c == '-' || c == '+' || c == '.' || c.isDigit()) parseNumber()
                else parseBareWord()
            }
        }
    }

    private fun parseObject(): JObj {
        val o = JObj()
        i++ // {
        while (i < n) {
            skipWs()
            if (i >= n) break
            val c = s[i]
            if (c == '}') { i++; break }
            if (c == ',') { i++; continue }
            if (c == '"' || c == '\'') {
                val key = parseString()
                skipWs()
                if (i < n && s[i] == ':') { i++; skipWs() }
                val v: JVal = if (i < n && (s[i] == ',' || s[i] == '}')) JNull else parseValue()
                o.map[key] = v
            } else {
                // stray token inside object: skip a bare word or char, keep going
                if (c.isLetter() || c == '_' || c == '$') {
                    val before = i
                    parseBareWord()
                    skipWs()
                    if (i < n && s[i] == ':') { i++; skipWs() }
                    if (i < n && (s[i] == ',' || s[i] == '}')) continue
                    if (i > before) {
                        val v = parseValue()
                        o.map[s.substring(before, i)] = v
                    }
                } else {
                    i++
                }
            }
        }
        return o
    }

    private fun parseArray(): JArr {
        val list = ArrayList<JVal>()
        i++ // [
        while (i < n) {
            skipWs()
            if (i >= n) break
            val c = s[i]
            if (c == ']') { i++; break }
            if (c == ',') { i++; continue }
            val before = i
            val v = parseValue()
            list.add(v)
            if (i == before) i++
        }
        return JArr(list)
    }

    private fun parseString(): String {
        val quote = s[i]
        i++
        val sb = StringBuilder()
        while (i < n) {
            val c = s[i]
            if (c == quote) { i++; break }
            if (c == '\\' && i + 1 < n) {
                i++
                when (val e = s[i]) {
                    'n' -> sb.append('\n')
                    't' -> sb.append('\t')
                    'r' -> sb.append('\r')
                    'b' -> sb.append('\b')
                    'f' -> sb.append('\u000C')
                    'u' -> {
                        if (i + 4 < n) {
                            val hex = s.substring(i + 1, i + 5)
                            val code = hex.toIntOrNull(16)
                            if (code != null) { sb.append(code.toChar()); i += 4 } else sb.append('u')
                        }
                    }
                    else -> sb.append(e)
                }
                i++
            } else {
                sb.append(c)
                i++
            }
        }
        return sb.toString()
    }

    private fun parseNumber(): JVal {
        val start = i
        if (i < n && (s[i] == '-' || s[i] == '+')) i++
        while (i < n) {
            val c = s[i]
            if (c.isDigit() || c == '.' || c == 'e' || c == 'E' || c == 'x' || c == 'X' ||
                ((c == '-' || c == '+') && i > start && (s[i - 1] == 'e' || s[i - 1] == 'E')) ||
                (c in 'a'..'f' || c in 'A'..'F') && s.substring(start, i).contains("0x", ignoreCase = true)
            ) i++ else break
        }
        val txt = s.substring(start, i)
        val d = when {
            txt.startsWith("0x", true) || txt.startsWith("-0x", true) || txt.startsWith("+0x", true) ->
                txt.replace("+", "").toLongOrNull(16)?.toDouble() ?: 0.0
            else -> txt.toDoubleOrNull() ?: 0.0
        }
        return JNum(d)
    }

    private fun parseBareWord(): JVal {
        val start = i
        while (i < n) {
            val c = s[i]
            if (c.isLetterOrDigit() || c == '_' || c == '.' || c == '+' || c == '-') i++ else break
        }
        if (i == start) { i++; return JNull }
        val w = s.substring(start, i)
        return when (w) {
            "true" -> JBool(true)
            "false" -> JBool(false)
            "null", "nil", "undefined" -> JNull
            else -> w.toDoubleOrNull()?.let { JNum(it) } ?: JStr(w)
        }
    }

    companion object {
        fun parse(text: String): JVal = LenientJson(text).parse()
    }
}
