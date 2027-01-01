package beammobile.engine

import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** Driver input, written by the UI thread and read by the simulation. */
class Controls {
    @Volatile var steer: Float = 0f      // -1 (left) .. +1 (right)
    @Volatile var throttle: Float = 0f   // 0..1
    @Volatile var brake: Float = 0f      // 0..1
}

/**
 * Rewritten soft-body vehicle simulation.
 *
 * Every jbeam node is a point mass; every jbeam beam is an XPBD distance constraint whose
 * compliance is derived from the original beamSpring. The constraint impulse gives a physical
 * force estimate which drives the soft-body behaviours of BeamNG: elastic deformation, plastic
 * yielding (beamDeform) and breaking (beamStrength).
 */
class SoftBodySim(val vehicle: Vehicle, val groundZ: Float = 0f) {

    val n: Int = vehicle.nodeCount
    val m: Int = vehicle.beamCount

    val restPos = vehicle.nodePos.copyOf()
    val pos = FloatArray(n * 3)
    val prev = FloatArray(n * 3)
    val vel = FloatArray(n * 3)
    val invMass = FloatArray(n)
    val radius = FloatArray(n) { NODE_RADIUS }
    val friction = vehicle.nodeFriction.copyOf()

    val rest = vehicle.beamRest.copyOf()
    val rest0 = vehicle.beamRest.copyOf()
    val broken = BooleanArray(m)
    var brokenCount = 0
        private set
    /** Monotonically increasing counter of broken beams, for haptics/statistics. */
    var breakEvents = 0
        private set
    val beamForce = FloatArray(m)
    val beamBreakForce = FloatArray(m)
    /** Debug: node ids of a beam to trace during solveBeams. */
    var traceBeamA = -1
    var traceBeamB = -1
    private var traceLeft = 40

    private val beamA = vehicle.beamA
    private val beamB = vehicle.beamB
    private val spring = vehicle.beamSpring
    private val damp = vehicle.beamDamp
    private val deform = vehicle.beamDeform
    private val strength = vehicle.beamStrength
    /** Preload offset (spawnLen - rest0): beamPrecompression pre-stress must not count as damage. */
    private val preloadGap = FloatArray(m) { vehicle.beamSpawnLen[it] - rest0[it] }

    val frontWheel: IntArray = vehicle.wheelFront
    val rearWheel: IntArray = vehicle.wheelRear
    val hasWheels: Boolean = frontWheel.isNotEmpty() && rearWheel.isNotEmpty()

    private val contactNX = FloatArray(n * 3)
    private val contactNY = FloatArray(n * 3)
    private val contactNZ = FloatArray(n * 3)
    private val hasGround = BooleanArray(n)
    private val hasSolid = BooleanArray(n)
    private val isWheel = BooleanArray(n)

    /** Vehicle frame, updated by [updateFrame]. */
    val center = FloatArray(3)
    val forward = floatArrayOf(0f, -1f, 0f)
    val right = floatArrayOf(1f, 0f, 0f)
    var speed = 0f
        private set
    var heading: Float = 0f
        private set

    /** Tuning */
    var substeps = 8
    var engineAccel = 7.5f
    var brakeDecel = 18f
    var maxSteerRad = 0.55f
    var frontGrip = 0.13f
    var rearGrip = 0.11f
    var plasticRate = 0.30f

    init {
        for (i in 0 until n) invMass[i] = 1f / vehicle.nodeMass[i]
        // Wheel hub nodes stand in for the procedurally generated tires: collide with the tire
        // radius, roll (no sliding friction) and barely bounce.
        for (arr in arrayOf(frontWheel, rearWheel, vehicle.wheelOther)) {
            for (i in arr) { radius[i] = WHEEL_RADIUS; friction[i] = 0.02f; isWheel[i] = true }
        }
        reset()
    }

    /** Resets to the rest pose placed at (spawnX, spawnY), optionally dropped from [dropHeight]. */
    fun reset(spawnX: Float = 0f, spawnY: Float = 0f, dropHeight: Float = 0f) {
        // place the vehicle so that the lowest contact sphere (tires included) just touches the ground
        var minZ = Float.MAX_VALUE
        for (i in 0 until n) {
            val z = restPos[i * 3 + 2] - radius[i]
            if (z < minZ) minZ = z
        }
        val offZ = -minZ + dropHeight
        for (i in 0 until n) {
            val k = i * 3
            pos[k] = restPos[k] + spawnX
            pos[k + 1] = restPos[k + 1] + spawnY
            pos[k + 2] = restPos[k + 2] + offZ
            prev[k] = pos[k]; prev[k + 1] = pos[k + 1]; prev[k + 2] = pos[k + 2]
            vel[k] = 0f; vel[k + 1] = 0f; vel[k + 2] = 0f
        }
        System.arraycopy(rest0, 0, rest, 0, m)
        broken.fill(false)
        beamForce.fill(0f)
        beamBreakForce.fill(0f)
        brokenCount = 0
        breakEvents = 0
        updateFrame()
    }

    fun updateFrame() {
        if (n == 0) return
        var cx = 0f; var cy = 0f; var cz = 0f
        var vx = 0f; var vy = 0f
        for (i in 0 until n) {
            val k = i * 3
            cx += pos[k]; cy += pos[k + 1]; cz += pos[k + 2]
            vx += vel[k]; vy += vel[k + 1]
        }
        val inv = 1f / n
        center[0] = cx * inv; center[1] = cy * inv; center[2] = cz * inv

        if (hasWheels) {
            var ffx = 0f; var ffy = 0f
            for (i in frontWheel) { ffx += pos[i * 3]; ffy += pos[i * 3 + 1] }
            ffx /= frontWheel.size; ffy /= frontWheel.size
            var rrx = 0f; var rry = 0f
            for (i in rearWheel) { rrx += pos[i * 3]; rry += pos[i * 3 + 1] }
            rrx /= rearWheel.size; rry /= rearWheel.size
            var fx = ffx - rrx
            var fy = ffy - rry
            val l = sqrt(fx * fx + fy * fy)
            if (l > 1e-4f) {
                fx /= l; fy /= l
                forward[0] = fx; forward[1] = fy; forward[2] = 0f
                right[0] = -fy; right[1] = fx; right[2] = 0f
            }
        } else {
            forward[0] = 0f; forward[1] = -1f; forward[2] = 0f
            right[0] = 1f; right[1] = 0f; right[2] = 0f
        }
        heading = kotlin.math.atan2(forward[1], forward[0])
        speed = vx * inv * forward[0] + vy * inv * forward[1]
    }

    /** Advances the simulation by frameDt using [substeps] XPBD substeps. */
    fun step(frameDt: Float, controls: Controls, solids: List<ConvexSolid>) {
        if (n == 0) return
        val dt = frameDt.coerceIn(0.001f, 0.05f)
        val h = dt / substeps
        val steer = controls.steer.coerceIn(-1f, 1f)
        val throttle = controls.throttle.coerceIn(0f, 1f)
        val brake = controls.brake.coerceIn(0f, 1f)
        for (s in 0 until substeps) substep(h, steer, throttle, brake, solids)
        updateFrame()
    }

    private fun substep(h: Float, steer: Float, throttle: Float, brake: Float, solids: List<ConvexSolid>) {
        val g = -9.81f * h
        for (i in 0 until n) vel[i * 3 + 2] += g

        if (hasWheels) applyDrive(h, steer, throttle, brake) else applyDriveSimple(h, throttle, brake)

        // integrate predicted positions
        for (k in 0 until n * 3) {
            prev[k] = pos[k]
            pos[k] += vel[k] * h
        }

        solveBeams(h)
        solveCollisions(solids)

        // velocities from positions
        val invH = 1f / h
        for (k in 0 until n * 3) vel[k] = (pos[k] - prev[k]) * invH

        // beam damping (velocity level)
        for (b in 0 until m) {
            if (broken[b]) continue
            val ia = beamA[b]; val ib = beamB[b]
            val a3 = ia * 3; val b3 = ib * 3
            var dx = pos[a3] - pos[b3]
            var dy = pos[a3 + 1] - pos[b3 + 1]
            var dz = pos[a3 + 2] - pos[b3 + 2]
            val len = sqrt(dx * dx + dy * dy + dz * dz)
            if (len < 1e-6f) continue
            dx /= len; dy /= len; dz /= len
            val vn = (vel[a3] - vel[b3]) * dx + (vel[a3 + 1] - vel[b3 + 1]) * dy + (vel[a3 + 2] - vel[b3 + 2]) * dz
            val w1 = invMass[ia]; val w2 = invMass[ib]; val ws = w1 + w2
            val c = damp[b] * h
            val gcoef = c / (1f + c * ws)
            if (gcoef <= 0f) continue
            val j = vn * gcoef
            vel[a3] -= w1 * j * dx; vel[a3 + 1] -= w1 * j * dy; vel[a3 + 2] -= w1 * j * dz
            vel[b3] += w2 * j * dx; vel[b3 + 1] += w2 * j * dy; vel[b3 + 2] += w2 * j * dz
        }

        // contacts: friction + restitution
        for (i in 0 until n) {
            val i3 = i * 3
            if (hasGround[i]) {
                val nx = 0f; val ny = 0f; val nz = 1f
                val rest = if (isWheel[i]) 0.02f else 0.10f
                applyContact(i, i3, nx, ny, nz, rest, friction[i] * 55f * h)
            }
            if (hasSolid[i]) {
                applyContact(i, i3, contactNX[i3], contactNY[i3], contactNZ[i3], 0.12f, friction[i] * 40f * h)
            }
        }

        // global aerodynamic drag & speed clamp
        val drag = 1f - 0.12f * h
        for (k in 0 until n * 3) {
            val v = vel[k] * drag
            vel[k] = if (v > MAX_SPEED) MAX_SPEED else if (v < -MAX_SPEED) -MAX_SPEED else v
        }
    }

    private fun applyContact(i: Int, i3: Int, nx: Float, ny: Float, nz: Float, restitution: Float, fricFactor: Float) {
        val vn = vel[i3] * nx + vel[i3 + 1] * ny + vel[i3 + 2] * nz
        if (vn < 0f) {
            val j = -(1f + restitution) * vn
            vel[i3] += nx * j; vel[i3 + 1] += ny * j; vel[i3 + 2] += nz * j
        }
        // tangential friction
        val vn2 = vel[i3] * nx + vel[i3 + 1] * ny + vel[i3 + 2] * nz
        var tx = vel[i3] - nx * vn2
        var ty = vel[i3 + 1] - ny * vn2
        var tz = vel[i3 + 2] - nz * vn2
        val f = fricFactor.coerceIn(0f, 0.6f)
        tx *= f; ty *= f; tz *= f
        vel[i3] = nx * vn2 + tx
        vel[i3 + 1] = ny * vn2 + ty
        vel[i3 + 2] = nz * vn2 + tz
    }

    private fun applyDrive(h: Float, steer: Float, throttle: Float, brake: Float) {
        // refresh frame from current positions
        var ffx = 0f; var ffy = 0f
        for (i in frontWheel) { ffx += pos[i * 3]; ffy += pos[i * 3 + 1] }
        ffx /= frontWheel.size; ffy /= frontWheel.size
        var rrx = 0f; var rry = 0f
        for (i in rearWheel) { rrx += pos[i * 3]; rry += pos[i * 3 + 1] }
        rrx /= rearWheel.size; rry /= rearWheel.size
        var fx = ffx - rrx; var fy = ffy - rry
        val l = sqrt(fx * fx + fy * fy)
        if (l > 1e-4f) { fx /= l; fy /= l } else { fx = 0f; fy = -1f }
        val rx = -fy; val ry = fx

        val a = steer * maxSteerRad
        val ca = cos(a); val sa = sin(a)
        // steered front direction and its side axis
        val fsx = fx * ca + rx * sa
        val fsy = fy * ca + ry * sa
        val ssx = -fsy; val ssy = fsx

        // Engine thrust on the whole body so the vehicle accelerates at engineAccel; the wheel
        // hub nodes below provide steering grip, holding the line and braking.
        if (throttle > 0f) {
            val dv = engineAccel * throttle * h
            val dx = fx * dv; val dy = fy * dv
            for (i in 0 until n) {
                val k = i * 3
                vel[k] += dx; vel[k + 1] += dy
            }
        }

        // lateral grip: front follows steering, rear holds the body line
        for (i in frontWheel) {
            val k = i * 3
            val lat = vel[k] * ssx + vel[k + 1] * ssy
            vel[k] -= ssx * lat * frontGrip
            vel[k + 1] -= ssy * lat * frontGrip
        }
        for (i in rearWheel) {
            val k = i * 3
            val lat = vel[k] * rx + vel[k + 1] * ry
            vel[k] -= rx * lat * rearGrip
            vel[k + 1] -= ry * lat * rearGrip
        }

        // brake: decelerate along forward (plus mild lateral damping)
        if (brake > 0f) {
            val maxDv = brakeDecel * brake * h
            val latK = (1f - (0.25f * brake * h * 60f).coerceAtMost(0.5f))
            for (i in 0 until n) {
                brakeNode(i, fx, fy, rx, ry, maxDv, latK)
            }
        }
    }

    private fun brakeNode(i: Int, fx: Float, fy: Float, rx: Float, ry: Float, maxDv: Float, latK: Float) {
        val k = i * 3
        val vf = vel[k] * fx + vel[k + 1] * fy
        val dv = if (vf > maxDv) maxDv else if (vf < -maxDv) -maxDv else vf
        vel[k] -= fx * dv
        vel[k + 1] -= fy * dv
        val vlat = vel[k] * rx + vel[k + 1] * ry
        vel[k] -= rx * vlat * (1f - latK)
        vel[k + 1] -= ry * vlat * (1f - latK)
    }

    /** Fallback for vehicles without wheel groups: thrust the whole body. */
    private fun applyDriveSimple(h: Float, throttle: Float, brake: Float) {
        val fx = forward[0]; val fy = forward[1]
        val dv = engineAccel * throttle * h
        val maxDv = brakeDecel * brake * h
        for (i in 0 until n) {
            val k = i * 3
            if (dv > 0f) { vel[k] += fx * dv; vel[k + 1] += fy * dv }
            if (maxDv > 0f) {
                val vf = vel[k] * fx + vel[k + 1] * fy
                val b = if (vf > maxDv) maxDv else if (vf < -maxDv) -maxDv else vf
                vel[k] -= fx * b; vel[k + 1] -= fy * b
            }
        }
    }

    private fun solveBeams(h: Float) {
        for (b in 0 until m) {
            if (broken[b]) continue
            val ia = beamA[b]; val ib = beamB[b]
            val a3 = ia * 3; val b3 = ib * 3
            var dx = pos[a3] - pos[b3]
            var dy = pos[a3 + 1] - pos[b3 + 1]
            var dz = pos[a3 + 2] - pos[b3 + 2]
            val len2 = dx * dx + dy * dy + dz * dz
            if (len2 < 1e-10f) continue
            val len = sqrt(len2)
            if (traceLeft > 0 && ((ia == traceBeamA && ib == traceBeamB) || (ia == traceBeamB && ib == traceBeamA))) {
                traceLeft--
                println("TRACE b=$b len=${"%.4f".format(len)} rest=${"%.4f".format(rest[b])} spawn=${"%.4f".format(vehicle.beamSpawnLen[b])} posA=(${"%.3f".format(pos[a3])},${"%.3f".format(pos[a3+1])},${"%.3f".format(pos[a3+2])}) posB=(${"%.3f".format(pos[b3])},${"%.3f".format(pos[b3+1])},${"%.3f".format(pos[b3+2])})")
            }
            val nx = dx / len; val ny = dy / len; val nz = dz / len
            val w1 = invMass[ia]; val w2 = invMass[ib]
            val ws = w1 + w2
            if (ws <= 0f) continue

            // Physical elastic force estimate relative to the preloaded spawn state.
            val vdx = vel[a3] - vel[b3]; val vdy = vel[a3 + 1] - vel[b3 + 1]; val vdz = vel[a3 + 2] - vel[b3 + 2]
            val relV = vdx * nx + vdy * ny + vdz * nz
            var c = len - rest[b]
            val strain = c - preloadGap[b]
            val force = spring[b] * abs(strain) + damp[b] * abs(relV)
            beamForce[b] = force

            val def = deform[b]
            if (def < 1e20f && force > def) {
                val ex = (force / def - 1f).coerceAtMost(5f)
                val rate = (plasticRate * ex * h * 60f).coerceAtMost(0.30f)
                val target = rest[b] + strain * rate
                val lo = rest0[b] * 0.15f
                val hi = rest0[b] * 3.0f
                rest[b] = target.coerceIn(lo, hi)
                c = len - rest[b]
            }
            if (force > strength[b] * BREAK_TOLERANCE) {
                broken[b] = true
                beamBreakForce[b] = force
                brokenCount++
                breakEvents++
                continue
            }

            // XPBD distance projection with compliance = 1 / beamSpring
            val alpha = 1f / (spring[b] * h * h)
            val dlam = -c / (ws + alpha)
            val p1 = dlam * w1
            val p2 = dlam * w2
            pos[a3] += nx * p1; pos[a3 + 1] += ny * p1; pos[a3 + 2] += nz * p1
            pos[b3] -= nx * p2; pos[b3 + 1] -= ny * p2; pos[b3 + 2] -= nz * p2
        }
    }

    private fun solveCollisions(solids: List<ConvexSolid>) {
        hasGround.fill(false)
        hasSolid.fill(false)
        for (i in 0 until n) {
            val k = i * 3
            val r = radius[i]
            if (pos[k + 2] < groundZ + r) {
                pos[k + 2] = groundZ + r
                hasGround[i] = true
                contactNX[k] = 0f; contactNY[k] = 0f; contactNZ[k] = 1f
            }
            for (s in solids) {
                val planes = s.planes
                var maxVal = -Float.MAX_VALUE
                var maxIdx = -1
                var p = 0
                val pc = s.planeCount
                while (p < pc) {
                    val o = p * 4
                    val valD = planes[o] * pos[k] + planes[o + 1] * pos[k + 1] + planes[o + 2] * pos[k + 2] - planes[o + 3]
                    if (valD > maxVal) { maxVal = valD; maxIdx = p }
                    p++
                }
                if (maxIdx >= 0 && maxVal > -r) {
                    val o = maxIdx * 4
                    val nx = planes[o]; val ny = planes[o + 1]; val nz = planes[o + 2]
                    val push = maxVal + r
                    pos[k] -= nx * push
                    pos[k + 1] -= ny * push
                    pos[k + 2] -= nz * push
                    hasSolid[i] = true
                    contactNX[k] = nx; contactNY[k] = ny; contactNZ[k] = nz
                }
            }
        }
    }

    /** Average permanent deformation ratio in [0..1] (for HUD). */
    fun damageRatio(): Float {
        if (m == 0) return 0f
        var sum = 0f
        for (b in 0 until m) {
            if (broken[b]) { sum += 1f; continue }
            val r0 = rest0[b]
            if (r0 > 1e-5f) sum += abs(rest[b] - r0) / r0
        }
        return (sum / m).coerceIn(0f, 1f)
    }

    /** Peak strain ratio among intact beams (for stress colouring range). */
    fun deformedFraction(): Float {
        if (m == 0) return 0f
        var cnt = 0
        for (b in 0 until m) {
            if (broken[b] || rest0[b] <= 1e-5f) continue
            if (abs(rest[b] - rest0[b]) / rest0[b] > 0.02f) cnt++
        }
        return cnt.toFloat() / m
    }

    companion object {
        const val NODE_RADIUS = 0.06f
        const val WHEEL_RADIUS = 0.32f
        const val MAX_SPEED = 70f
        const val BREAK_TOLERANCE = 1.1f
    }
}
