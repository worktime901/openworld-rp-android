package com.worktime901.openworldrp;

import android.opengl.GLES20;
import android.opengl.GLSurfaceView;
import android.opengl.Matrix;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.nio.ShortBuffer;
import java.util.ArrayList;
import java.util.List;
import java.util.Random;

import javax.microedition.khronos.egl.EGLConfig;
import javax.microedition.khronos.opengles.GL10;

/**
 * Lightweight 3D open-world prototype in raw OpenGL ES 2.0 (no dependencies):
 * a small procedural city, a drivable car, an on-foot player character,
 * money pickups and touch controls. This is the GitHub-Actions-buildable
 * companion of the Unreal Engine 5 project in the repository root.
 */
public class GameRenderer implements GLSurfaceView.Renderer {

    public interface Listener {
        void onStats(int speedKmh, String mode, int money);
    }

    // Input flags written by the Activity's touch buttons (UI thread).
    public volatile boolean inputForward;
    public volatile boolean inputBack;
    public volatile boolean inputLeft;
    public volatile boolean inputRight;
    private volatile boolean pendingToggleVehicle;

    private final Listener listener;

    // World state (all in meters; yaw 0 faces +Z, forward = (sin, 0, cos))
    private float carX, carZ, carYawDeg, carSpeed;
    private float playerX, playerZ, playerYawDeg, playerSpeed;
    private boolean inVehicle = true;
    private int money = 25000;
    private float wheelSpinDeg;
    private float totalTime;
    private float cameraYawOffsetRad;
    private float cameraPitchOffset;

    private long lastFrameNanos;
    private long lastHudMs;
    private float aspect = 1.0f;

    // GL state
    private int program;
    private int attribPos, attribNorm, uniformMvp, uniformModel, uniformColor;
    private FloatBuffer positionBuffer, normalBuffer;
    private ShortBuffer indexBuffer;

    private final float[] proj = new float[16];
    private final float[] view = new float[16];
    private final float[] vp = new float[16];
    private final float[] mvp = new float[16];
    private final float[] model = new float[16];
    private final float[] parent = new float[16];

    private static final class BoxSpec {
        final float x, y, z, sx, sy, sz, yawDeg, r, g, b;
        BoxSpec(float x, float y, float z, float sx, float sy, float sz, float yawDeg, float r, float g, float b) {
            this.x = x; this.y = y; this.z = z;
            this.sx = sx; this.sy = sy; this.sz = sz;
            this.yawDeg = yawDeg; this.r = r; this.g = g; this.b = b;
        }
    }

    private static final class Pickup {
        final float x, z;
        boolean taken;
        Pickup(float x, float z) { this.x = x; this.z = z; }
    }

    private final List<BoxSpec> staticBoxes = new ArrayList<>();
    private final List<float[]> colliders = new ArrayList<>(); // minX,maxX,minZ,maxZ
    private final List<Pickup> pickups = new ArrayList<>();

    public GameRenderer(Listener listener) {
        this.listener = listener;
        carX = 0f; carZ = 0f; carYawDeg = 0f; carSpeed = 0f;
        playerX = 2.2f; playerZ = 0f; playerYawDeg = 0f; playerSpeed = 0f;
        generateCity();
    }

    public void requestToggleVehicle() {
        pendingToggleVehicle = true;
    }

    public void addCameraOffset(float yawDeltaRad, float pitchDelta) {
        cameraYawOffsetRad = clamp(cameraYawOffsetRad + yawDeltaRad, -1.4f, 1.4f);
        cameraPitchOffset = clamp(cameraPitchOffset + pitchDelta, -0.35f, 0.9f);
    }

    // ------------------------------------------------------------------ city

    private void addStatic(float x, float y, float z, float sx, float sy, float sz, float yaw,
                           float r, float g, float b) {
        staticBoxes.add(new BoxSpec(x, y, z, sx, sy, sz, yaw, r, g, b));
    }

    private void generateCity() {
        Random rnd = new Random(1337L);
        float[] roadCenters = {-108f, -72f, -36f, 0f, 36f, 72f, 108f};
        float[] blockCenters = {-90f, -54f, -18f, 18f, 54f, 90f};
        float[][] palette = {
                {0.55f, 0.57f, 0.62f}, {0.68f, 0.60f, 0.52f}, {0.45f, 0.54f, 0.68f},
                {0.74f, 0.65f, 0.52f}, {0.62f, 0.52f, 0.48f}, {0.40f, 0.47f, 0.58f},
                {0.80f, 0.75f, 0.66f}, {0.50f, 0.50f, 0.50f},
        };

        // Ground + roads + lane dashes
        addStatic(0f, -0.06f, 0f, 260f, 0.12f, 260f, 0f, 0.20f, 0.42f, 0.20f);
        for (float c : roadCenters) {
            addStatic(c, 0.02f, 0f, 10f, 0.06f, 240f, 0f, 0.16f, 0.16f, 0.17f);
            addStatic(0f, 0.03f, c, 240f, 0.06f, 10f, 0f, 0.16f, 0.16f, 0.17f);
            for (float t = -114f; t <= 114f; t += 12f) {
                addStatic(c, 0.08f, t, 0.35f, 0.05f, 3f, 0f, 0.92f, 0.92f, 0.88f);
                addStatic(t, 0.09f, c, 3f, 0.05f, 0.35f, 0f, 0.92f, 0.92f, 0.88f);
            }
        }

        // Blocks, buildings, trees
        for (float cx : blockCenters) {
            for (float cz : blockCenters) {
                addStatic(cx, 0.09f, cz, 28f, 0.10f, 28f, 0f, 0.62f, 0.62f, 0.60f);
                int buildings = 2 + rnd.nextInt(2);
                for (int i = 0; i < buildings; i++) {
                    float bw = 8f + rnd.nextFloat() * 6f;
                    float bd = 8f + rnd.nextFloat() * 6f;
                    float bh = 7f + rnd.nextFloat() * 21f;
                    float maxOx = Math.max(0f, 12f - bw / 2f);
                    float maxOz = Math.max(0f, 12f - bd / 2f);
                    float bx = cx + (rnd.nextFloat() * 2f - 1f) * maxOx;
                    float bz = cz + (rnd.nextFloat() * 2f - 1f) * maxOz;
                    float[] col = palette[rnd.nextInt(palette.length)];
                    addStatic(bx, bh / 2f, bz, bw, bh, bd, 0f, col[0], col[1], col[2]);
                    addStatic(bx, bh + 0.15f, bz, bw + 0.4f, 0.3f, bd + 0.4f, 0f, 0.20f, 0.20f, 0.22f);
                    // Glass band on the south face
                    addStatic(bx, bh * 0.55f, bz - bd / 2f - 0.06f, bw * 0.75f, bh * 0.5f, 0.12f, 0f,
                            0.35f, 0.55f, 0.72f);
                    colliders.add(new float[]{bx - bw / 2f, bx + bw / 2f, bz - bd / 2f, bz + bd / 2f});
                }
                int trees = 1 + rnd.nextInt(3);
                for (int i = 0; i < trees; i++) {
                    float tx = cx + (rnd.nextFloat() * 2f - 1f) * 11f;
                    float tz = cz + (rnd.nextFloat() * 2f - 1f) * 11f;
                    addStatic(tx, 0.8f, tz, 0.35f, 1.6f, 0.35f, 0f, 0.40f, 0.28f, 0.16f);
                    addStatic(tx, 2.4f, tz, 2.2f, 2.0f, 2.2f, 45f, 0.18f, 0.50f, 0.20f);
                }
            }
        }

        // Money pickups along roads
        for (int i = 0; i < 14; i++) {
            float c = roadCenters[rnd.nextInt(roadCenters.length)];
            float along = -110f + rnd.nextFloat() * 220f;
            float lane = (rnd.nextBoolean() ? -3f : 3f);
            if (rnd.nextBoolean()) {
                pickups.add(new Pickup(c + lane, along));
            } else {
                pickups.add(new Pickup(along, c + lane));
            }
        }
    }

    // ------------------------------------------------------------------- GL

    private static final String VERTEX_SHADER =
            "attribute vec3 aPos;\n" +
            "attribute vec3 aNorm;\n" +
            "uniform mat4 uMVP;\n" +
            "uniform mat4 uModel;\n" +
            "varying vec3 vNorm;\n" +
            "varying float vDist;\n" +
            "void main() {\n" +
            "  vec4 wp = uModel * vec4(aPos, 1.0);\n" +
            "  vNorm = mat3(uModel) * aNorm;\n" +
            "  gl_Position = uMVP * vec4(aPos, 1.0);\n" +
            "  vDist = gl_Position.w;\n" +
            "}\n";

    private static final String FRAGMENT_SHADER =
            "precision mediump float;\n" +
            "uniform vec3 uColor;\n" +
            "varying vec3 vNorm;\n" +
            "varying float vDist;\n" +
            "void main() {\n" +
            "  vec3 n = normalize(vNorm);\n" +
            "  vec3 lightDir = normalize(vec3(-0.4, 0.8, 0.3));\n" +
            "  float diff = max(dot(n, lightDir), 0.0);\n" +
            "  vec3 col = uColor * (0.38 + 0.72 * diff);\n" +
            "  float fog = clamp((vDist - 45.0) / 170.0, 0.0, 1.0);\n" +
            "  col = mix(col, vec3(0.58, 0.72, 0.86), fog * 0.65);\n" +
            "  gl_FragColor = vec4(col, 1.0);\n" +
            "}\n";

    private static int loadShader(int type, String source) {
        int shader = GLES20.glCreateShader(type);
        GLES20.glShaderSource(shader, source);
        GLES20.glCompileShader(shader);
        int[] status = new int[1];
        GLES20.glGetShaderiv(shader, GLES20.GL_COMPILE_STATUS, status, 0);
        if (status[0] == 0) {
            throw new RuntimeException("Shader compile failed: " + GLES20.glGetShaderInfoLog(shader));
        }
        return shader;
    }

    private static FloatBuffer floatBuffer(float[] data) {
        ByteBuffer bb = ByteBuffer.allocateDirect(data.length * 4);
        bb.order(ByteOrder.nativeOrder());
        FloatBuffer buffer = bb.asFloatBuffer();
        buffer.put(data);
        buffer.position(0);
        return buffer;
    }

    private static ShortBuffer shortBuffer(short[] data) {
        ByteBuffer bb = ByteBuffer.allocateDirect(data.length * 2);
        bb.order(ByteOrder.nativeOrder());
        ShortBuffer buffer = bb.asShortBuffer();
        buffer.put(data);
        buffer.position(0);
        return buffer;
    }

    private void initGl() {
        int vs = loadShader(GLES20.GL_VERTEX_SHADER, VERTEX_SHADER);
        int fs = loadShader(GLES20.GL_FRAGMENT_SHADER, FRAGMENT_SHADER);
        program = GLES20.glCreateProgram();
        GLES20.glAttachShader(program, vs);
        GLES20.glAttachShader(program, fs);
        GLES20.glLinkProgram(program);
        int[] linkStatus = new int[1];
        GLES20.glGetProgramiv(program, GLES20.GL_LINK_STATUS, linkStatus, 0);
        if (linkStatus[0] == 0) {
            throw new RuntimeException("Program link failed: " + GLES20.glGetProgramInfoLog(program));
        }

        attribPos = GLES20.glGetAttribLocation(program, "aPos");
        attribNorm = GLES20.glGetAttribLocation(program, "aNorm");
        uniformMvp = GLES20.glGetUniformLocation(program, "uMVP");
        uniformModel = GLES20.glGetUniformLocation(program, "uModel");
        uniformColor = GLES20.glGetUniformLocation(program, "uColor");

        // Unit cube (24 verts, 12 triangles) spanning -0.5..0.5 on each axis.
        float[] pos = {
                // +Z
                -0.5f, -0.5f, 0.5f,   0.5f, -0.5f, 0.5f,   0.5f, 0.5f, 0.5f,   -0.5f, 0.5f, 0.5f,
                // -Z
                0.5f, -0.5f, -0.5f,  -0.5f, -0.5f, -0.5f,  -0.5f, 0.5f, -0.5f,   0.5f, 0.5f, -0.5f,
                // +X
                0.5f, -0.5f, 0.5f,   0.5f, -0.5f, -0.5f,   0.5f, 0.5f, -0.5f,   0.5f, 0.5f, 0.5f,
                // -X
                -0.5f, -0.5f, -0.5f,  -0.5f, -0.5f, 0.5f,  -0.5f, 0.5f, 0.5f,  -0.5f, 0.5f, -0.5f,
                // +Y
                -0.5f, 0.5f, 0.5f,   0.5f, 0.5f, 0.5f,   0.5f, 0.5f, -0.5f,  -0.5f, 0.5f, -0.5f,
                // -Y
                -0.5f, -0.5f, -0.5f,   0.5f, -0.5f, -0.5f,   0.5f, -0.5f, 0.5f,  -0.5f, -0.5f, 0.5f,
        };
        float[] norm = {
                0, 0, 1,  0, 0, 1,  0, 0, 1,  0, 0, 1,
                0, 0, -1,  0, 0, -1,  0, 0, -1,  0, 0, -1,
                1, 0, 0,  1, 0, 0,  1, 0, 0,  1, 0, 0,
                -1, 0, 0,  -1, 0, 0,  -1, 0, 0,  -1, 0, 0,
                0, 1, 0,  0, 1, 0,  0, 1, 0,  0, 1, 0,
                0, -1, 0,  0, -1, 0,  0, -1, 0,  0, -1, 0,
        };
        short[] idx = new short[36];
        for (int f = 0; f < 6; f++) {
            short b = (short) (f * 4);
            idx[f * 6] = b;
            idx[f * 6 + 1] = (short) (b + 1);
            idx[f * 6 + 2] = (short) (b + 2);
            idx[f * 6 + 3] = b;
            idx[f * 6 + 4] = (short) (b + 2);
            idx[f * 6 + 5] = (short) (b + 3);
        }
        positionBuffer = floatBuffer(pos);
        normalBuffer = floatBuffer(norm);
        indexBuffer = shortBuffer(idx);

        GLES20.glEnable(GLES20.GL_DEPTH_TEST);
        GLES20.glEnable(GLES20.GL_CULL_FACE);
        GLES20.glClearColor(0.45f, 0.65f, 0.85f, 1.0f);
    }

    @Override
    public void onSurfaceCreated(GL10 gl, EGLConfig config) {
        initGl();
        lastFrameNanos = System.nanoTime();
    }

    @Override
    public void onSurfaceChanged(GL10 gl, int width, int height) {
        GLES20.glViewport(0, 0, width, height);
        aspect = height > 0 ? (float) width / (float) height : 1.0f;
    }

    @Override
    public void onDrawFrame(GL10 gl) {
        long now = System.nanoTime();
        float dt = (now - lastFrameNanos) / 1_000_000_000f;
        lastFrameNanos = now;
        if (dt < 0f || dt > 0.05f) dt = 0.05f;
        totalTime += dt;

        update(dt);
        render();
        reportHud();
    }

    // ---------------------------------------------------------------- update

    private static float clamp(float v, float min, float max) {
        return Math.max(min, Math.min(max, v));
    }

    private void toggleVehicle() {
        if (inVehicle) {
            inVehicle = false;
            float latX = -(float) Math.cos(Math.toRadians(carYawDeg));
            float latZ = (float) Math.sin(Math.toRadians(carYawDeg));
            playerX = carX + latX * 1.8f;
            playerZ = carZ + latZ * 1.8f;
            playerYawDeg = carYawDeg;
            playerSpeed = 0f;
        } else {
            float d = (float) Math.hypot(playerX - carX, playerZ - carZ);
            if (d < 4.0f) {
                inVehicle = true;
                carSpeed = 0f;
            }
        }
    }

    private boolean collides(float x, float z, float radius) {
        for (float[] c : colliders) {
            if (x + radius > c[0] && x - radius < c[1] && z + radius > c[2] && z - radius < c[3]) {
                return true;
            }
        }
        return false;
    }

    private float[] moveWithCollision(float x, float z, float dx, float dz, float radius) {
        float nx = clamp(x + dx, -118f, 118f);
        float nz = clamp(z + dz, -118f, 118f);
        if (!collides(nx, z, radius)) x = nx;
        if (!collides(x, nz, radius)) z = nz;
        return new float[]{x, z};
    }

    private void update(float dt) {
        if (pendingToggleVehicle) {
            pendingToggleVehicle = false;
            toggleVehicle();
        }
        float steer = (inputRight ? 1f : 0f) - (inputLeft ? 1f : 0f);

        if (inVehicle) {
            if (inputForward) {
                carSpeed += 22f * dt;
            } else if (inputBack) {
                if (carSpeed > 0.5f) {
                    carSpeed -= 32f * dt;
                } else {
                    carSpeed -= 12f * dt;
                }
            } else {
                carSpeed -= carSpeed * 1.2f * dt;
            }
            carSpeed = clamp(carSpeed, -14f, 48f);
            float dirSign = carSpeed >= 0f ? 1f : -1f;
            float speedFactor = clamp(Math.abs(carSpeed) / 10f, 0f, 1f);
            carYawDeg -= steer * 72f * speedFactor * dirSign * dt;

            float rad = (float) Math.toRadians(carYawDeg);
            float[] moved = moveWithCollision(carX, carZ,
                    (float) Math.sin(rad) * carSpeed * dt,
                    (float) Math.cos(rad) * carSpeed * dt, 1.35f);
            carX = moved[0];
            carZ = moved[1];
            wheelSpinDeg += carSpeed * dt * 57.29578f / 0.35f;
            playerX = carX;
            playerZ = carZ;
            playerYawDeg = carYawDeg;
        } else {
            playerYawDeg -= steer * 150f * dt;
            float targetSpeed = inputForward ? 6.5f : (inputBack ? -3f : 0f);
            playerSpeed += (targetSpeed - playerSpeed) * Math.min(1f, dt * 10f);
            float rad = (float) Math.toRadians(playerYawDeg);
            float[] moved = moveWithCollision(playerX, playerZ,
                    (float) Math.sin(rad) * playerSpeed * dt,
                    (float) Math.cos(rad) * playerSpeed * dt, 0.5f);
            playerX = moved[0];
            playerZ = moved[1];
        }

        cameraYawOffsetRad *= Math.max(0f, 1f - 1.4f * dt);

        // Pickups
        float checkX = inVehicle ? carX : playerX;
        float checkZ = inVehicle ? carZ : playerZ;
        float checkR = inVehicle ? 2.2f : 1.4f;
        for (Pickup p : pickups) {
            if (!p.taken && Math.hypot(p.x - checkX, p.z - checkZ) < checkR) {
                p.taken = true;
                money += 100;
            }
        }
    }

    private void reportHud() {
        long nowMs = System.currentTimeMillis();
        if (listener == null || nowMs - lastHudMs < 200) return;
        lastHudMs = nowMs;
        int kmh = Math.round((inVehicle ? Math.abs(carSpeed) : Math.abs(playerSpeed)) * 3.6f);
        String mode;
        if (inVehicle) {
            mode = "В машине • E — выйти";
        } else if (Math.hypot(playerX - carX, playerZ - carZ) < 4.0f) {
            mode = "Пешком • E — сесть";
        } else {
            mode = "Пешком";
        }
        listener.onStats(kmh, mode, money);
    }

    // ---------------------------------------------------------------- render

    private void setModel(float x, float y, float z, float yawDeg, float rotXDeg,
                          float sx, float sy, float sz, float[] out) {
        Matrix.setIdentityM(out, 0);
        Matrix.translateM(out, 0, x, y, z);
        if (yawDeg != 0f) Matrix.rotateM(out, 0, yawDeg, 0f, 1f, 0f);
        if (rotXDeg != 0f) Matrix.rotateM(out, 0, rotXDeg, 1f, 0f, 0f);
        Matrix.scaleM(out, 0, sx, sy, sz);
    }

    private void drawBox(float[] modelMatrix, float r, float g, float b) {
        Matrix.multiplyMM(mvp, 0, vp, 0, modelMatrix, 0);
        GLES20.glUniformMatrix4fv(uniformMvp, 1, false, mvp, 0);
        GLES20.glUniformMatrix4fv(uniformModel, 1, false, modelMatrix, 0);
        GLES20.glUniform3f(uniformColor, r, g, b);
        GLES20.glDrawElements(GLES20.GL_TRIANGLES, 36, GLES20.GL_UNSIGNED_SHORT, indexBuffer);
    }

    private void drawBox(float x, float y, float z, float sx, float sy, float sz, float yawDeg,
                         float r, float g, float b) {
        setModel(x, y, z, yawDeg, 0f, sx, sy, sz, model);
        drawBox(model, r, g, b);
    }

    private void drawPart(float[] parentMatrix, float lx, float ly, float lz,
                          float sx, float sy, float sz, float rotXDeg,
                          float r, float g, float b) {
        System.arraycopy(parentMatrix, 0, model, 0, 16);
        Matrix.translateM(model, 0, lx, ly, lz);
        if (rotXDeg != 0f) Matrix.rotateM(model, 0, rotXDeg, 1f, 0f, 0f);
        Matrix.scaleM(model, 0, sx, sy, sz);
        drawBox(model, r, g, b);
    }

    private void render() {
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT | GLES20.GL_DEPTH_BUFFER_BIT);
        GLES20.glUseProgram(program);

        Matrix.perspectiveM(proj, 0, 65f, aspect, 0.1f, 500f);

        float targetX, targetY, targetZ, distance, height;
        float headingDeg;
        if (inVehicle) {
            targetX = carX; targetY = 1.1f; targetZ = carZ;
            distance = 10f; height = 3.6f;
            headingDeg = carYawDeg;
        } else {
            targetX = playerX; targetY = 1.3f; targetZ = playerZ;
            distance = 6.5f; height = 2.4f;
            headingDeg = playerYawDeg;
        }
        float camYawRad = (float) Math.toRadians(headingDeg) + cameraYawOffsetRad;
        float camHeight = height * (1f + cameraPitchOffset * 1.5f);
        float eyeX = targetX - (float) Math.sin(camYawRad) * distance;
        float eyeZ = targetZ - (float) Math.cos(camYawRad) * distance;
        Matrix.setLookAtM(view, 0,
                eyeX, camHeight, eyeZ,
                targetX, targetY, targetZ,
                0f, 1f, 0f);
        Matrix.multiplyMM(vp, 0, proj, 0, view, 0);

        GLES20.glEnableVertexAttribArray(attribPos);
        GLES20.glEnableVertexAttribArray(attribNorm);
        GLES20.glVertexAttribPointer(attribPos, 3, GLES20.GL_FLOAT, false, 0, positionBuffer);
        GLES20.glVertexAttribPointer(attribNorm, 3, GLES20.GL_FLOAT, false, 0, normalBuffer);
        GLES20.glBindBuffer(GLES20.GL_ELEMENT_ARRAY_BUFFER, 0);

        // Static city
        for (BoxSpec b : staticBoxes) {
            drawBox(b.x, b.y, b.z, b.sx, b.sy, b.sz, b.yawDeg, b.r, b.g, b.b);
        }

        // Pickups
        for (int i = 0; i < pickups.size(); i++) {
            Pickup p = pickups.get(i);
            if (p.taken) continue;
            float bob = 1.1f + (float) Math.sin(totalTime * 2.2f + i) * 0.25f;
            drawBox(p.x, bob, p.z, 0.9f, 0.9f, 0.9f, (totalTime * 90f + i * 40f) % 360f,
                    1.0f, 0.78f, 0.12f);
        }

        // Car
        setModel(carX, 0f, carZ, carYawDeg, 0f, 1f, 1f, 1f, parent);
        drawPart(parent, 0f, 0.62f, 0f, 1.8f, 0.7f, 4.5f, 0f, 0.78f, 0.08f, 0.08f);           // body
        drawPart(parent, 0f, 1.22f, -0.25f, 1.55f, 0.6f, 2.3f, 0f, 0.08f, 0.14f, 0.22f);       // cabin
        drawPart(parent, -0.6f, 0.72f, 2.26f, 0.4f, 0.2f, 0.08f, 0f, 1.0f, 0.92f, 0.55f);      // headlight L
        drawPart(parent, 0.6f, 0.72f, 2.26f, 0.4f, 0.2f, 0.08f, 0f, 1.0f, 0.92f, 0.55f);       // headlight R
        drawPart(parent, -0.6f, 0.72f, -2.26f, 0.4f, 0.2f, 0.08f, 0f, 0.85f, 0.10f, 0.12f);    // tail L
        drawPart(parent, 0.6f, 0.72f, -2.26f, 0.4f, 0.2f, 0.08f, 0f, 0.85f, 0.10f, 0.12f);     // tail R
        float[][] wheelPos = {{-0.95f, 1.45f}, {0.95f, 1.45f}, {-0.95f, -1.45f}, {0.95f, -1.45f}};
        for (float[] wp : wheelPos) {
            drawPart(parent, wp[0], 0.35f, wp[1], 0.35f, 0.7f, 0.7f, wheelSpinDeg, 0.05f, 0.05f, 0.06f);
        }

        // Player (only visible on foot)
        if (!inVehicle) {
            setModel(playerX, 0f, playerZ, playerYawDeg, 0f, 1f, 1f, 1f, parent);
            drawPart(parent, -0.16f, 0.45f, 0f, 0.22f, 0.9f, 0.24f, 0f, 0.16f, 0.20f, 0.45f); // leg L
            drawPart(parent, 0.16f, 0.45f, 0f, 0.22f, 0.9f, 0.24f, 0f, 0.16f, 0.20f, 0.45f);  // leg R
            drawPart(parent, 0f, 1.25f, 0f, 0.62f, 0.7f, 0.30f, 0f, 0.90f, 0.45f, 0.10f);     // torso
            drawPart(parent, -0.42f, 1.25f, 0f, 0.18f, 0.65f, 0.20f, 0f, 0.95f, 0.78f, 0.58f); // arm L
            drawPart(parent, 0.42f, 1.25f, 0f, 0.18f, 0.65f, 0.20f, 0f, 0.95f, 0.78f, 0.58f);  // arm R
            drawPart(parent, 0f, 1.85f, 0f, 0.34f, 0.34f, 0.34f, 0f, 0.95f, 0.78f, 0.58f);     // head
        }

        GLES20.glDisableVertexAttribArray(attribPos);
        GLES20.glDisableVertexAttribArray(attribNorm);
    }
}
