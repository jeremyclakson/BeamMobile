package beammobile.engine

import java.io.ByteArrayInputStream
import java.io.File
import java.io.InputStream
import java.util.zip.ZipFile
import java.util.zip.ZipInputStream

/** Loads BeamNG vehicle archives (the original content zips or trimmed jbeam-only packs). */
object VehicleLoader {
    private const val MAX_JBEAM_BYTES = 6 * 1024 * 1024

    /** Parses all *.jbeam entries of an in-memory zip (trimmed packs) into [into]. */
    fun parseJBeamArchive(input: InputStream, into: MutableMap<String, Part>): Int {
        var count = 0
        ZipInputStream(input.buffered()).use { zis ->
            while (true) {
                val e = zis.nextEntry ?: break
                if (!e.isDirectory && e.name.lowercase().endsWith(".jbeam")) {
                    val bytes = readLimited(zis, MAX_JBEAM_BYTES)
                    if (bytes.isNotEmpty()) {
                        for (p in JBeamParser.parseFile(String(bytes, Charsets.UTF_8))) {
                            into[p.name] = p
                            count++
                        }
                    }
                }
                zis.closeEntry()
            }
        }
        return count
    }

    /** Parses only *.jbeam entries of a zip on disk; large DAE/DDS entries are never decompressed. */
    fun parseJBeamZipFile(file: File, into: MutableMap<String, Part>): Int {
        var count = 0
        ZipFile(file).use { zf ->
            val entries = zf.entries()
            while (entries.hasMoreElements()) {
                val e = entries.nextElement()
                if (e.isDirectory || !e.name.lowercase().endsWith(".jbeam")) continue
                if (e.size > MAX_JBEAM_BYTES) continue
                val bytes = zf.getInputStream(e).use { readLimited(it, MAX_JBEAM_BYTES) }
                if (bytes.isEmpty()) continue
                for (p in JBeamParser.parseFile(String(bytes, Charsets.UTF_8))) {
                    into[p.name] = p
                    count++
                }
            }
        }
        return count
    }

    fun parseBytesSafe(bytes: ByteArray, into: MutableMap<String, Part>): Int = try {
        parseJBeamArchive(ByteArrayInputStream(bytes), into)
    } catch (t: Throwable) {
        0
    }

    /** Builds a vehicle from an on-disk BeamNG zip plus shared common parts. */
    fun loadVehicleFile(file: File, commonParts: Map<String, Part>, key: String): Vehicle? {
        val parts = HashMap<String, Part>(commonParts) // vehicle parts override common ones
        try {
            parseJBeamZipFile(file, parts)
        } catch (t: Throwable) {
            return null
        }
        return assemble(parts, key)
    }

    /** Builds a vehicle from in-memory zip bytes (trimmed packs / imports) plus shared common parts. */
    fun loadVehicle(vehicleZip: ByteArray, commonZip: ByteArray?, key: String): Vehicle? {
        val parts = HashMap<String, Part>(512)
        if (commonZip != null) parseBytesSafe(commonZip, parts)
        parseBytesSafe(vehicleZip, parts)
        return assemble(parts, key)
    }

    /** Parses the shared parts archive once and returns the immutable part map. */
    fun loadCommonParts(commonZip: ByteArray): Map<String, Part> {
        val parts = HashMap<String, Part>(256)
        parseBytesSafe(commonZip, parts)
        return parts
    }

    fun loadCommonParts(file: File): Map<String, Part> {
        val parts = HashMap<String, Part>(256)
        parseJBeamZipFile(file, parts)
        return parts
    }

    private fun assemble(parts: Map<String, Part>, key: String): Vehicle? {
        val base = key.substringAfterLast('/').substringAfterLast('\\').removeSuffix(".zip").substringBefore(" (").trim()
        return VehicleAssembler.assemble(parts, key, base)
    }

    private fun readLimited(input: InputStream, limit: Int): ByteArray {
        val out = java.io.ByteArrayOutputStream(16384)
        val buf = ByteArray(8192)
        var total = 0
        while (true) {
            val r = input.read(buf)
            if (r <= 0) break
            if (total < limit) {
                val take = minOf(r, limit - total)
                out.write(buf, 0, take)
                total += take
            }
        }
        return out.toByteArray()
    }
}
