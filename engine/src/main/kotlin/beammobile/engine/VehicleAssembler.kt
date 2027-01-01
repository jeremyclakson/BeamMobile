package beammobile.engine

/**
 * Assembles a drivable soft-body vehicle from BeamNG jbeam parts following the slot tree,
 * the same way the game resolves a vehicle's default configuration.
 */
class Vehicle(
    val key: String,
    val displayName: String,
    val nodeIds: Array<String>,
    /** Rest positions in meters, 3 floats per node. */
    val nodePos: FloatArray,
    val nodeMass: FloatArray,
    val nodeFriction: FloatArray,
    val nodeGroups: Array<List<String>>,
    val beamA: IntArray,
    val beamB: IntArray,
    val beamRest: FloatArray,
    val beamSpring: FloatArray,
    val beamDamp: FloatArray,
    val beamDeform: FloatArray,
    val beamStrength: FloatArray,
    val beamSupport: BooleanArray,
    /** Uncompressed geometric length at spawn; differs from beamRest when beamPrecompression is used. */
    val beamSpawnLen: FloatArray,
    val usedParts: List<String> = emptyList(),
) {
    val nodeCount: Int get() = nodeIds.size
    val beamCount: Int get() = beamA.size

    val totalMass: Float = nodeMass.sum()

    /** Indices of nodes that belong to wheel groups (wheel_FL / wheel_FR / wheel_RL / wheel_RR). */
    val wheelFront: IntArray
    val wheelRear: IntArray
    val wheelOther: IntArray

    init {
        val f = ArrayList<Int>()
        val r = ArrayList<Int>()
        val o = ArrayList<Int>()
        for (i in nodeIds.indices) {
            val ws = nodeGroups[i].firstOrNull { isWheelGroup(it) } ?: continue
            val u = ws.uppercase()
            when {
                u.contains("FL") || u.contains("FR") || u.contains("_F") || u.endsWith("F") -> f.add(i)
                u.contains("RL") || u.contains("RR") || u.contains("_R") || u.endsWith("R") -> r.add(i)
                else -> o.add(i)
            }
        }
        wheelFront = f.toIntArray()
        wheelRear = r.toIntArray()
        wheelOther = o.toIntArray()
    }

    companion object {
        fun isWheelGroup(g: String): Boolean {
            val l = g.lowercase()
            // BeamNG wheel parts tag their hub nodes as wheelhub_FL / wheelhub_FR / wheelhub_RL / wheelhub_RR
            return l.startsWith("wheelhub_") || (l.startsWith("wheel_") && !l.startsWith("wheelhub"))
        }
    }
}

object VehicleAssembler {

    /**
     * @param parts all candidate parts keyed by part name
     * @param preferredMain name of the main part to prefer (e.g. zip base name)
     */
    fun assemble(parts: Map<String, Part>, key: String, preferredMain: String? = null): Vehicle? {
        val mains = parts.values.filter { it.slotType == "main" }
        if (mains.isEmpty()) return null
        val main = mains.firstOrNull { it.name == preferredMain }
            ?: mains.firstOrNull { preferredMain != null && it.name.contains(preferredMain, ignoreCase = true) }
            ?: mains.first()

        val visited = HashSet<String>()
        val nodeMap = LinkedHashMap<String, NodeDef>()
        val beamDefs = ArrayList<BeamDef>()
        val usedParts = ArrayList<String>()

        fun visit(partName: String) {
            if (!visited.add(partName)) return
            val p = parts[partName] ?: return
            usedParts.add(partName)
            for (n in p.nodes) {
                if (!nodeMap.containsKey(n.id)) nodeMap[n.id] = n
            }
            for (b in p.beams) beamDefs.add(b)
            for (s in p.slots) visit(s.defaultPart)
        }
        visit(main.name)

        if (nodeMap.isEmpty()) return null

        // Unit detection: legacy mods are in inches
        var minX = Float.MAX_VALUE; var maxX = -Float.MAX_VALUE
        var minY = Float.MAX_VALUE; var maxY = -Float.MAX_VALUE
        var minZ = Float.MAX_VALUE; var maxZ = -Float.MAX_VALUE
        for (n in nodeMap.values) {
            if (n.x < minX) minX = n.x; if (n.x > maxX) maxX = n.x
            if (n.y < minY) minY = n.y; if (n.y > maxY) maxY = n.y
            if (n.z < minZ) minZ = n.z; if (n.z > maxZ) maxZ = n.z
        }
        val extent = maxOf(maxX - minX, maxY - minY, maxZ - minZ)
        val scale = if (extent > 12f) 0.0254f else 1.0f

        val idToIndex = HashMap<String, Int>(nodeMap.size * 2)
        val ids = arrayOfNulls<String>(nodeMap.size)
        val pos = FloatArray(nodeMap.size * 3)
        val mass = FloatArray(nodeMap.size)
        val fric = FloatArray(nodeMap.size)
        val groups = arrayOfNulls<List<String>>(nodeMap.size)
        var ni = 0
        for ((id, n) in nodeMap) {
            idToIndex[id] = ni
            ids[ni] = id
            pos[ni * 3] = n.x * scale
            pos[ni * 3 + 1] = n.y * scale
            pos[ni * 3 + 2] = n.z * scale
            mass[ni] = n.mass.coerceIn(0.15f, 2000f)
            fric[ni] = n.friction.coerceIn(0f, 2f)
            groups[ni] = n.group
            ni++
        }

        val aList = ArrayList<Int>()
        val bList = ArrayList<Int>()
        val restList = ArrayList<Float>()
        val springList = ArrayList<Float>()
        val dampList = ArrayList<Float>()
        val deformList = ArrayList<Float>()
        val strengthList = ArrayList<Float>()
        val supportList = ArrayList<Boolean>()
        val spawnLenList = ArrayList<Float>()
        val seenPairs = HashSet<Long>()

        for (bd in beamDefs) {
            val ia = idToIndex[bd.a] ?: continue
            val ib = idToIndex[bd.b] ?: continue
            if (ia == ib) continue
            val lo = minOf(ia, ib).toLong()
            val hi = maxOf(ia, ib).toLong()
            val pk = (lo shl 32) or hi
            if (!seenPairs.add(pk)) continue
            val dx = pos[ia * 3] - pos[ib * 3]
            val dy = pos[ia * 3 + 1] - pos[ib * 3 + 1]
            val dz = pos[ia * 3 + 2] - pos[ib * 3 + 2]
            val raw = kotlin.math.sqrt(dx * dx + dy * dy + dz * dz)
            if (raw < 1e-4f) continue
            // NOTE: beamPrecompression is intentionally ignored: a shorter rest length in a
            // position-based solver would make pre-stressed body beams collapse at spawn.
            val rest = raw
            aList.add(ia); bList.add(ib)
            restList.add(rest)
            spawnLenList.add(raw)
            springList.add(bd.spring)
            dampList.add(bd.damp)
            deformList.add(bd.deform)
            strengthList.add(bd.strength)
            supportList.add(bd.support)
        }

        return Vehicle(
            key = key,
            displayName = main.infoName,
            nodeIds = ids.requireNoNulls(),
            nodePos = pos,
            nodeMass = mass,
            nodeFriction = fric,
            nodeGroups = groups.requireNoNulls(),
            beamA = aList.toIntArray(),
            beamB = bList.toIntArray(),
            beamRest = restList.toFloatArray(),
            beamSpring = springList.toFloatArray(),
            beamDamp = dampList.toFloatArray(),
            beamDeform = deformList.toFloatArray(),
            beamStrength = strengthList.toFloatArray(),
            beamSupport = supportList.toBooleanArray(),
            beamSpawnLen = spawnLenList.toFloatArray(),
            usedParts = usedParts,
        )
    }
}
