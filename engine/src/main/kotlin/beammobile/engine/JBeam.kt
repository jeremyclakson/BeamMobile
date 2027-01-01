package beammobile.engine

/** A slot entry of a part: the slot id and the default part chosen for it. */
data class SlotDef(val slot: String, val defaultPart: String)

data class NodeDef(
    val id: String,
    val x: Float,
    val y: Float,
    val z: Float,
    val mass: Float,
    val group: List<String>,
    val friction: Float,
)

data class BeamDef(
    val a: String,
    val b: String,
    val spring: Float,
    val damp: Float,
    val deform: Float,
    val strength: Float,
    val precompression: Float,
    val support: Boolean,
    val breakGroup: String?,
)

data class Part(
    val name: String,
    val infoName: String,
    val slotType: String,
    val slots: List<SlotDef>,
    val nodes: List<NodeDef>,
    val beams: List<BeamDef>,
)

/** Parses BeamNG .jbeam text into parts (top-level objects). */
object JBeamParser {

    fun parseFile(text: String): List<Part> {
        val root = try {
            LenientJson(text).parse() as? JObj
        } catch (t: Throwable) {
            null
        } ?: return emptyList()
        val out = ArrayList<Part>(root.map.size)
        for ((name, v) in root.map) {
            val o = v as? JObj ?: continue
            out.add(parsePart(name, o))
        }
        return out
    }

    private fun parsePart(name: String, o: JObj): Part {
        val info = o["information"] as? JObj
        val infoName = info?.get("name").str()?.trim().orEmpty().ifEmpty { name }
        val slotType = o["slotType"].str()?.trim().orEmpty()

        val slots = ArrayList<SlotDef>()
        (o["slots"] as? JArr)?.items?.forEach { sv ->
            val a = sv as? JArr ?: return@forEach
            val first = a.items.getOrNull(0).str() ?: return@forEach
            if (first == "type") return@forEach
            val def = a.items.getOrNull(1).str()?.trim() ?: ""
            if (def.isNotEmpty() && def != "null") slots.add(SlotDef(first, def))
        }

        val nodes = (o["nodes"] as? JArr)?.let { parseNodes(it) } ?: emptyList()
        val beams = (o["beams"] as? JArr)?.let { parseBeams(it) } ?: emptyList()
        return Part(name, infoName, slotType, slots, nodes, beams)
    }

    private fun groupList(v: JVal): List<String> = when (v) {
        is JStr -> if (v.v.isBlank()) emptyList() else v.v.split(' ').filter { it.isNotBlank() }
        is JArr -> v.items.mapNotNull { it.str()?.takeIf { s -> s.isNotBlank() } }
        else -> emptyList()
    }

    private fun parseNodes(arr: JArr): List<NodeDef> {
        val out = ArrayList<NodeDef>()
        var defMass = 5.0f
        var defFriction = 0.5f
        var defGroup: List<String> = emptyList()

        fun applyDict(o: JObj, curMass: Float, curFriction: Float, curGroup: List<String>): Triple<Float, Float, List<String>> {
            var m = curMass
            var f = curFriction
            var g = curGroup
            o["group"]?.let { g = groupList(it) }
            o["nodeWeight"]?.num()?.let { if (it > 0.0) m = it.toFloat() }
            o["frictionCoef"]?.num()?.let { if (it >= 0.0) f = it.toFloat() }
            return Triple(m, f, g)
        }

        for (item in arr.items) {
            when (item) {
                is JObj -> {
                    val r = applyDict(item, defMass, defFriction, defGroup)
                    defMass = r.first; defFriction = r.second; defGroup = r.third
                }
                is JArr -> {
                    val it0 = item.items
                    val id = it0.getOrNull(0).str() ?: continue
                    if (id == "id") continue
                    val x = it0.getOrNull(1).num() ?: continue
                    val y = it0.getOrNull(2).num() ?: continue
                    val z = it0.getOrNull(3).num() ?: continue
                    var m = defMass
                    var f = defFriction
                    var g = defGroup
                    for (k in 4 until it0.size) {
                        val ov = it0[k] as? JObj ?: continue
                        val r = applyDict(ov, m, f, g)
                        m = r.first; f = r.second; g = r.third
                    }
                    out.add(NodeDef(id, x.toFloat(), y.toFloat(), z.toFloat(), m, g, f))
                }
                else -> {}
            }
        }
        return out
    }

    private fun fnum(v: JVal?): Float? = when (v) {
        is JNum -> v.v.toFloat()
        is JStr -> {
            val t = v.v.trim()
            when {
                t.equals("FLT_MAX", true) || t.equals("inf", true) || t.equals("1e+30", true) || t.equals("1e30", true) -> Float.MAX_VALUE
                else -> t.toFloatOrNull()
            }
        }
        else -> null
    }

    private fun parseBeams(arr: JArr): List<BeamDef> {
        val out = ArrayList<BeamDef>()
        var defSpring = 2.0e6f
        var defDamp = 300f
        var defDeform = Float.MAX_VALUE
        var defStrength = Float.MAX_VALUE
        var defPre = 1.0f
        var defType = ""
        var defBreakGroup: String? = null

        for (item in arr.items) {
            when (item) {
                is JObj -> {
                    fnum(item["beamSpring"])?.let { defSpring = it }
                    fnum(item["beamDamp"])?.let { defDamp = it }
                    fnum(item["beamDeform"])?.let { defDeform = it }
                    fnum(item["beamStrength"])?.let { defStrength = it }
                    fnum(item["beamPrecompression"])?.let { defPre = it }
                    item["beamType"].str()?.let { defType = it }
                    item["breakGroup"].str()?.let { defBreakGroup = it }
                }
                is JArr -> {
                    val a = item.items.getOrNull(0).str() ?: continue
                    val b = item.items.getOrNull(1).str() ?: continue
                    if (a == "id1:" || b == "id2:") continue
                    if (a == b) continue
                    var spring = defSpring
                    var damp = defDamp
                    var deform = defDeform
                    var strength = defStrength
                    var pre = defPre
                    var type = defType
                    var breakGroup = defBreakGroup
                    val ov = item.items.getOrNull(2) as? JObj
                    if (ov != null) {
                        fnum(ov["beamSpring"])?.let { spring = it }
                        fnum(ov["beamDamp"])?.let { damp = it }
                        fnum(ov["beamDeform"])?.let { deform = it }
                        fnum(ov["beamStrength"])?.let { strength = it }
                        fnum(ov["beamPrecompression"])?.let { pre = it }
                        ov["beamType"].str()?.let { type = it }
                        ov["breakGroup"].str()?.let { breakGroup = it }
                    }
                    val tl = type.lowercase()
                    if (tl.contains("hydro")) continue // hydraulic beams are not simulated
                    val support = tl.contains("support")
                    out.add(
                        BeamDef(
                            a = a, b = b,
                            spring = if (spring > 0f) spring else 1.0e6f,
                            damp = if (damp >= 0f) damp else 0f,
                            deform = deform,
                            strength = strength,
                            precompression = if (pre > 0f && pre < 2f) pre else 1.0f,
                            support = support,
                            breakGroup = breakGroup,
                        )
                    )
                }
                else -> {}
            }
        }
        return out
    }
}
