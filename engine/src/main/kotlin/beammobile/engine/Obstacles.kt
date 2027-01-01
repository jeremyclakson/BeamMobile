package beammobile.engine

/**
 * Static collision world for the crash sandbox.
 * Every solid is a convex polyhedron described by outward planes: n·p <= d is inside.
 * A render mesh (pos3 + normal3 per vertex, GL_TRIANGLES) is stored alongside.
 */
class ConvexSolid(
    val planes: FloatArray, // 4 floats per plane: nx, ny, nz, d  (inside when n·p <= d)
    val mesh: FloatArray,   // 6 floats per vertex: px, py, pz, nx, ny, nz
    val color: FloatArray,  // r, g, b
) {
    val planeCount: Int get() = planes.size / 4
    val vertexCount: Int get() = mesh.size / 6
}

class Scenario(val name: String, val solids: List<ConvexSolid>)

object Scenarios {
    val names = listOf("平地", "撞墙测试", "飞跃跳台")

    fun build(index: Int): Scenario = when (index % names.size) {
        1 -> Scenario(names[1], listOf(
            box(cx = 0f, cy = -22f, cz = 1.5f, hx = 7f, hy = 0.6f, hz = 1.5f, r = 0.62f, g = 0.62f, b = 0.66f), // concrete wall
            box(cx = -4.5f, cy = -9f, cz = 0.5f, hx = 0.7f, hy = 0.7f, hz = 0.5f, r = 0.95f, g = 0.62f, b = 0.15f),
            box(cx = 4.5f, cy = -9f, cz = 0.5f, hx = 0.7f, hy = 0.7f, hz = 0.5f, r = 0.95f, g = 0.62f, b = 0.15f),
        ))
        2 -> Scenario(names[2], listOf(
            ramp(x0 = -4.5f, x1 = 4.5f, yLow = -13f, yHigh = -25f, height = 2.0f, r = 0.75f, g = 0.72f, b = 0.30f),
            box(cx = 0f, cy = -52f, cz = 1.5f, hx = 9f, hy = 0.6f, hz = 1.5f, r = 0.62f, g = 0.62f, b = 0.66f),
        ))
        else -> Scenario(names[0], emptyList())
    }

    fun box(cx: Float, cy: Float, cz: Float, hx: Float, hy: Float, hz: Float, r: Float, g: Float, b: Float): ConvexSolid {
        val planes = floatArrayOf(
            1f, 0f, 0f, cx + hx,
            -1f, 0f, 0f, -(cx - hx),
            0f, 1f, 0f, cy + hy,
            0f, -1f, 0f, -(cy - hy),
            0f, 0f, 1f, cz + hz,
            0f, 0f, -1f, -(cz - hz),
        )
        // 6 faces, each 2 triangles = 36 vertices
        val x0 = cx - hx; val x1 = cx + hx
        val y0 = cy - hy; val y1 = cy + hy
        val z0 = cz - hz; val z1 = cz + hz
        val m = MeshBuilder()
        // +Z top
        m.quad(x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1, 0f, 0f, 1f)
        // -Z bottom
        m.quad(x0, y1, z0, x1, y1, z0, x1, y0, z0, x0, y0, z0, 0f, 0f, -1f)
        // +X
        m.quad(x1, y0, z0, x1, y1, z0, x1, y1, z1, x1, y0, z1, 1f, 0f, 0f)
        // -X
        m.quad(x0, y1, z0, x0, y0, z0, x0, y0, z1, x0, y1, z1, -1f, 0f, 0f)
        // +Y
        m.quad(x1, y1, z0, x0, y1, z0, x0, y1, z1, x1, y1, z1, 0f, 1f, 0f)
        // -Y
        m.quad(x0, y0, z0, x1, y0, z0, x1, y0, z1, x0, y0, z1, 0f, -1f, 0f)
        return ConvexSolid(planes, m.build(), floatArrayOf(r, g, b))
    }

    /** Wedge ramp: flat ground at yLow, rising to [height] at yHigh (yHigh < yLow), finite width in X. */
    fun ramp(x0: Float, x1: Float, yLow: Float, yHigh: Float, height: Float, r: Float, g: Float, b: Float): ConvexSolid {
        val run = (yLow - yHigh).toFloat()
        // top surface: z = height * (yLow - y) / run  =>  (height/run) * y + z <= height*yLow/run
        val nx = 0f
        val ny = height / run
        val nz = 1f
        val nl = kotlin.math.sqrt(ny * ny + nz * nz)
        val nyn = ny / nl
        val nzn = nz / nl
        val dn = (height * yLow / run) / nl
        val planes = floatArrayOf(
            1f, 0f, 0f, x1,
            -1f, 0f, 0f, -x0,
            0f, 1f, 0f, yLow,
            0f, -1f, 0f, -yHigh,
            0f, nyn, nzn, dn,
        )
        val m = MeshBuilder()
        // slope (quad from low edge to top edge)
        m.quad(x0, yLow, 0f, x1, yLow, 0f, x1, yHigh, height, x0, yHigh, height, nx, nyn, nzn)
        // back vertical face at yHigh
        m.quad(x0, yHigh, 0f, x1, yHigh, 0f, x1, yHigh, height, x0, yHigh, height, 0f, -1f, 0f)
        // left side (x = x0) triangle: (yLow,0), (yHigh,0), (yHigh,height)
        m.tri(x0, yLow, 0f, x0, yHigh, 0f, x0, yHigh, height, -1f, 0f, 0f)
        // right side (x = x1)
        m.tri(x1, yHigh, 0f, x1, yLow, 0f, x1, yHigh, height, 1f, 0f, 0f)
        return ConvexSolid(planes, m.build(), floatArrayOf(r, g, b))
    }

    private class MeshBuilder {
        private val data = ArrayList<Float>(256)
        private fun v(px: Float, py: Float, pz: Float, nx: Float, ny: Float, nz: Float) {
            data.add(px); data.add(py); data.add(pz); data.add(nx); data.add(ny); data.add(nz)
        }
        fun quad(ax: Float, ay: Float, az: Float, bx: Float, by: Float, bz: Float,
                 cx: Float, cy: Float, cz: Float, dx: Float, dy: Float, dz: Float,
                 nx: Float, ny: Float, nz: Float) {
            v(ax, ay, az, nx, ny, nz); v(bx, by, bz, nx, ny, nz); v(cx, cy, cz, nx, ny, nz)
            v(ax, ay, az, nx, ny, nz); v(cx, cy, cz, nx, ny, nz); v(dx, dy, dz, nx, ny, nz)
        }
        fun tri(ax: Float, ay: Float, az: Float, bx: Float, by: Float, bz: Float,
                cx: Float, cy: Float, cz: Float, nx: Float, ny: Float, nz: Float) {
            v(ax, ay, az, nx, ny, nz); v(bx, by, bz, nx, ny, nz); v(cx, cy, cz, nx, ny, nz)
        }
        fun build(): FloatArray = data.toFloatArray()
    }
}
