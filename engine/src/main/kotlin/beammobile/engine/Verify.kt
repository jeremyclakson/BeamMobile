package beammobile.engine

import java.io.File
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * JVM verification harness: assembles real BeamNG vehicles from the game content folder and
 * verifies parsing, numerical stability, soft-body deformation and driving.
 */
private class Check(val label: String, val ok: Boolean, val detail: String)

private fun finite(sim: SoftBodySim): Boolean {
    for (v in sim.pos) if (v.isNaN() || v.isInfinite()) return false
    for (v in sim.vel) if (v.isNaN() || v.isInfinite()) return false
    return true
}

private fun runFrames(sim: SoftBodySim, frames: Int, controls: Controls, solids: List<ConvexSolid>, onFrame: (() -> Unit)? = null) {
    val dt = 1f / 60f
    for (i in 0 until frames) {
        sim.step(dt, controls, solids)
        onFrame?.invoke()
    }
}

fun main(args: Array<String>) {
    val dir = File(args.getOrNull(0) ?: "E:/game/content/vehicles")
    println("BeamMobile engine verify | vehicles dir = ${dir.absolutePath}")
    val common = File(dir, "common.zip")
    if (!common.exists()) {
        println("FATAL: common.zip not found"); kotlin.system.exitProcess(2)
    }
    val commonBytes = common.readBytes()
    val tCommon = System.nanoTime()
    val commonParts = VehicleLoader.loadCommonParts(common)
    println("common parts parsed in ${(System.nanoTime() - tCommon) / 1_000_000} ms, parts=${commonParts.size}")
    val candidates = listOf(
        "coupe.zip", "etk800.zip", "sunburst.zip", "pessima.zip", "pickup.zip", "van.zip",
        "hatch.zip", "legran.zip", "moonhawk.zip", "barstow.zip", "miramar.zip", "fullsize.zip",
        "roamer.zip", "pigeon.zip", "super.zip", "sbr.zip", "etkc.zip", "etki.zip", "hopper.zip",
    ).let { list -> if (args.size > 1) list.filter { it == args[1] || it == "${args[1]}.zip" } else list }

    var totalChecks = 0
    var failed = 0
    val summary = ArrayList<String>()

    for (name in candidates) {
        val f = File(dir, name)
        if (!f.exists()) continue
        val t0 = System.nanoTime()
        val vehicle = VehicleLoader.loadVehicleFile(f, commonParts, name) ?: run {
            println("[SKIP] $name : assembly failed"); null
        } ?: continue
        val loadMs = (System.nanoTime() - t0) / 1_000_000
        val checks = ArrayList<Check>()
        if (name == "coupe.zip") {
            println("DEBUG coupe wheel parts used: " + vehicle.usedParts.filter { it.contains("wheel", true) || it.contains("tire", true) })
            println("DEBUG coupe parts map has steelwheel_01a_14x5.5_F: " + commonParts.containsKey("steelwheel_01a_14x5.5_F"))
            println("DEBUG coupe wheel-ish node groups: " + vehicle.nodeGroups.flatMap { it }.filter { it.contains("wheel", true) }.distinct().take(12))
        }

        // --- assembly sanity
        checks.add(Check("assembly", vehicle.nodeCount >= 50 && vehicle.beamCount >= 100,
            "nodes=${vehicle.nodeCount}, beams=${vehicle.beamCount}, wheelF=${vehicle.wheelFront.size}, wheelR=${vehicle.wheelRear.size}, mass=${"%.0f".format(vehicle.totalMass)}kg, load=${loadMs}ms"))

        val sim = SoftBodySim(vehicle)
        val solids = Scenarios.build(0).solids
        val ctl = Controls()
        if (name == "coupe.zip" && args.size > 2 && args[2] == "trace") {
            val ia = vehicle.nodeIds.indexOf("f6r")
            val ib = vehicle.nodeIds.indexOf("f2r")
            for (b in 0 until vehicle.beamCount) {
                if ((vehicle.beamA[b] == ia && vehicle.beamB[b] == ib) || (vehicle.beamA[b] == ib && vehicle.beamB[b] == ia)) {
                    sim.traceBeamA = ia; sim.traceBeamB = ib
                    println("TRACE setup beam $b ${vehicle.nodeIds[ia]}-${vehicle.nodeIds[ib]} traceA=$ia traceB=$ib")
                }
            }
        }

        // --- settle test: spawn on ground, should rest quietly
        sim.reset(0f, 0f, 0f)
        val prevBroken = BooleanArray(sim.m)
        var printedBreaks = 0
        val settleFrames = 180
        for (fr in 0 until settleFrames) {
            sim.step(1f / 60f, ctl, solids)
            if (name == "coupe.zip" && sim.brokenCount > 0 && printedBreaks < 16) {
                for (b in 0 until sim.m) {
                    if (sim.broken[b] && !prevBroken[b]) {
                        prevBroken[b] = true
                        if (printedBreaks < 16) {
                            printedBreaks++
                            println("   DEBUG first-break frame=$fr beam ${vehicle.nodeIds[vehicle.beamA[b]]}-${vehicle.nodeIds[vehicle.beamB[b]]} k=${vehicle.beamSpring[b]} damp=${vehicle.beamDamp[b]} str=${vehicle.beamStrength[b]} def=${vehicle.beamDeform[b]} preloadGap=${"%.4f".format(vehicle.beamSpawnLen[b] - sim.rest0[b])} brkF=${"%.0f".format(sim.beamBreakForce[b])} spawnLen=${"%.3f".format(vehicle.beamSpawnLen[b])} curRest=${"%.3f".format(sim.rest[b])}")
                        }
                    }
                }
            }
        }
        runFrames(sim, 0, ctl, solids)
        val restOk = finite(sim)
        var maxSpeedAfterSettle = 0f
        runFrames(sim, 60, ctl, solids) {
            val sp = sqrt(sim.vel[0] * sim.vel[0] + sim.vel[1] * sim.vel[1] + sim.vel[2] * sim.vel[2])
            if (sp > maxSpeedAfterSettle) maxSpeedAfterSettle = sp
        }
        // sample centre-of-mass drift
        val restZ = sim.center[2]
        if (sim.brokenCount > 0 && name == "coupe.zip") {
            val brokenIdx = (0 until sim.m).filter { sim.broken[it] }
            println("   DEBUG settled broken=${brokenIdx.size}")
            for (it in brokenIdx.take(14)) {
                println("      beam ${vehicle.nodeIds[vehicle.beamA[it]]}-${vehicle.nodeIds[vehicle.beamB[it]]} k=${vehicle.beamSpring[it]} damp=${vehicle.beamDamp[it]} str=${vehicle.beamStrength[it]} def=${vehicle.beamDeform[it]} rest0=${"%.3f".format(sim.rest0[it])} brkF=${"%.0f".format(sim.beamBreakForce[it])}")
            }
        }
        if (false) {
            val idx = (0 until sim.n).sortedByDescending { i ->
                val vx = sim.vel[i * 3]; val vy = sim.vel[i * 3 + 1]; val vz = sim.vel[i * 3 + 2]
                vx * vx + vy * vy + vz * vz
            }.take(8)
            for (i in idx) {
                println("   DEBUG fast node ${vehicle.nodeIds[i]} groups=${vehicle.nodeGroups[i]} pos=(${"%.2f".format(sim.pos[i * 3])},${"%.2f".format(sim.pos[i * 3 + 1])},${"%.2f".format(sim.pos[i * 3 + 2])}) vel=(${"%.2f".format(sim.vel[i * 3])},${"%.2f".format(sim.vel[i * 3 + 1])},${"%.2f".format(sim.vel[i * 3 + 2])})")
            }
            val brokenIdx = (0 until sim.m).filter { sim.broken[it] }.take(10)
            println("   DEBUG broken beams: " + brokenIdx.map { "${vehicle.nodeIds[vehicle.beamA[it]]}-${vehicle.nodeIds[vehicle.beamB[it]]} str=${vehicle.beamStrength[it]} def=${vehicle.beamDeform[it]} rest=${"%.3f".format(sim.rest0[it])} k=${vehicle.beamSpring[it]} brkF=${"%.0f".format(sim.beamBreakForce[it])}" })
        }
        checks.add(Check("settle", restOk && maxSpeedAfterSettle < 0.35f,
            "after 4s: maxNodeSpeed=%.3f m/s, centerZ=%.3f, broken=${sim.brokenCount}".format(maxSpeedAfterSettle, restZ)))

        // --- drop/crash test: 3 m drop, must crumple and not explode
        sim.reset(0f, 0f, 3.0f)
        var peakSpeed = 0f
        var brokenDuringDrop = 0
        runFrames(sim, 240, ctl, solids) {
            for (i in 0 until sim.n) {
                val vx = sim.vel[i * 3]; val vy = sim.vel[i * 3 + 1]; val vz = sim.vel[i * 3 + 2]
                val sp = sqrt(vx * vx + vy * vy + vz * vz)
                if (sp > peakSpeed) peakSpeed = sp
            }
            brokenDuringDrop = sim.brokenCount
        }
        val dropFinite = finite(sim)
        val damage = sim.damageRatio()
        val dropOk = dropFinite && peakSpeed < 40f && damage > 0.0005f
        checks.add(Check("drop3m", dropOk,
            "finite=$dropFinite peakNodeSpeed=%.1f m/s damage=%.3f broken=%d/%d".format(peakSpeed, damage, brokenDuringDrop, sim.m)))

        // --- drive test: full throttle 3 s along forward
        sim.reset(0f, 0f, 0f)
        runFrames(sim, 60, ctl, solids)
        val startX = sim.center[0]; val startY = sim.center[1]
        val fx0 = sim.forward[0]; val fy0 = sim.forward[1]
        ctl.throttle = 1f
        runFrames(sim, 180, ctl, solids)
        val dist = (sim.center[0] - startX) * fx0 + (sim.center[1] - startY) * fy0
        val sp = sim.speed
        ctl.throttle = 0f
        checks.add(Check("drive", finite(sim) && dist > 4f && sp > 2f,
            "3s throttle: dist=%.1f m speed=%.1f m/s broken=%d".format(dist, sp, sim.brokenCount)))

        // --- steer test: throttle + right steer 2 s, heading must change
        sim.reset(0f, 0f, 0f)
        runFrames(sim, 30, ctl, solids)
        val h0 = sim.heading
        ctl.throttle = 1f; ctl.steer = 1f
        runFrames(sim, 150, ctl, solids)
        ctl.throttle = 0f; ctl.steer = 0f
        var dh = sim.heading - h0
        while (dh > Math.PI) dh -= (2 * Math.PI).toFloat()
        while (dh < -Math.PI) dh += (2 * Math.PI).toFloat()
        checks.add(Check("steer", finite(sim) && abs(dh) > 0.15f,
            "2.5s steer right: headingDelta=%.2f rad, speed=%.1f".format(dh, sim.speed)))

        // --- brake test: accelerate then brake to near stop
        sim.reset(0f, 0f, 0f)
        runFrames(sim, 30, ctl, solids)
        ctl.throttle = 1f; ctl.steer = 0f
        runFrames(sim, 120, ctl, solids)
        val vBefore = sim.speed
        ctl.throttle = 0f; ctl.brake = 1f
        runFrames(sim, 180, ctl, solids)
        val vAfter = sim.speed
        ctl.brake = 0f
        checks.add(Check("brake", finite(sim) && vBefore > 3f && abs(vAfter) < 1.5f,
            "before=%.1f m/s after3sBrake=%.1f m/s".format(vBefore, vAfter)))

        // --- wall crash test: drive full throttle into scenario wall (forward is -Y, wall at y=-22)
        val wallSolids = Scenarios.build(1).solids
        sim.reset(0f, 2f, 0f)
        runFrames(sim, 30, ctl, wallSolids)
        ctl.throttle = 1f
        var brokenPeak = 0
        var crashFinite = true
        for (i in 0 until 420) {
            sim.step(1f / 60f, ctl, wallSolids)
            if (i % 10 == 0) {
                if (!finite(sim)) { crashFinite = false; break }
                if (sim.brokenCount > brokenPeak) brokenPeak = sim.brokenCount
            }
        }
        ctl.throttle = 0f
        checks.add(Check("wallCrash", crashFinite && finite(sim) && sim.brokenCount > 0 && sim.brokenCount < sim.m,
            "broken=%d/%d damage=%.3f finite=$crashFinite".format(sim.brokenCount, sim.m, sim.damageRatio())))

        val okCount = checks.count { it.ok }
        totalChecks += checks.size
        failed += checks.size - okCount
        summary.add("${if (okCount == checks.size) "PASS" else "FAIL"}  $name  ${vehicle.displayName}  ($okCount/${checks.size})")
        println("\n== $name | ${vehicle.displayName} | nodes=${vehicle.nodeCount} beams=${vehicle.beamCount} mass=${"%.0f".format(vehicle.totalMass)}kg | load ${loadMs}ms")
        for (c in checks) {
            println("   [${if (c.ok) " OK " else "FAIL"}] ${c.label.padEnd(10)} ${c.detail}")
        }
    }

    println("\n================ SUMMARY ================")
    for (l in summary) println(l)
    println("checks: ${totalChecks - failed}/$totalChecks passed")
    if (failed > 0) kotlin.system.exitProcess(1)
}
