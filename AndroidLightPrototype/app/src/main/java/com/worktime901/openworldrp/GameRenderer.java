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
 * OpenWorld RP Light v0.2 - a small but complete open-world game in raw
 * OpenGL ES 2.0 (no dependencies): procedural city, on-foot character,
 * several drivable cars, AI traffic, taxi-order missions, fuel + gas
 * station, money pickups, jump/sprint/handbrake and touch controls.
 * This is the GitHub-Actions-buildable companion of the UE5 project.
 */
public class GameRenderer implements GLSurfaceView.Renderer {

    public interface Listener {
        void onStats(int speedKmh, String mode, int money, int fuelPercent, int ordersCompleted);
    }

    public static final float[] ROAD_CENTERS = {-144f, -108f, -72f, -36f, 0f, 36f, 72f, 108f, 144f};
    public static final float GAS_X = 108f;
    public static final float GAS_Z = -108f;
    private static final float WORLD_EDGE = 148f;
    private static final int MISSION_PICKUP = 0;
    private static final int MISSION_TO_DEST = 1;
    private static final float[][] AI_CORNERS = {{36f, 36f}, {-36f, 36f}, {-36f, -36f}, {36f, -36f}};

    // Input flags written by the Activity's touch buttons (UI thread).
    public volatile boolean inputForward;
    public volatile boolean inputBack;
    public volatile boolean inputLeft;
    public volatile boolean inputRight;
    public volatile boolean inputHandbrake;
    private volatile boolean pendingToggleVehicle;
    private volatile boolean pendingJump;
    private volatile boolean sprintToggle;

    // Minimap snapshot (written on the GL thread, read by MinimapView).
    public volatile float snapPlayerX, snapPlayerZ, snapTargetX, snapTargetZ;
    public volatile boolean snapOnFoot;
    public volatile float[][] snapVehicles;

    private final Listener listener;
    private final List<Vehicle> vehicles = new ArrayList<>();
    private int activeVehicle = 0;
    private boolean inVehicle = true;

    private float playerX = 2.2f, playerZ = 0f, playerYawDeg = 0f, playerSpeed = 0f;
    private float jumpY = 0f, jumpVel = 0f;

    private volatile int money;
    private volatile int ordersCompleted;
    private int missionState = MISSION_PICKUP;
    private boolean passengerInCar = false;
    private float passengerX, passengerZ, passengerYawDeg;
    private float destX, destZ;
    private int missionPayout = 300;
    private final Random missionRandom = new Random(4242L);

    private float wheelSpinDegTotal;
    private float totalTime;
    private float cameraYawOffsetRad;
    private float cameraPitchOffset;

    private long lastFrameNanos;
    private long lastHudMs;
    private float aspect = 1.0f;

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

    private static final class Vehicle {
        float x, z, yawDeg, speed;
        float fuel = 100f;
        float wheelSpinDeg;
        final float r, g, b;
        final boolean ai;
        int aiWaypoint = 0;

        Vehicle(float x, float z, float yawDeg, float r, float g, float b, boolean ai) {
            this.x = x; this.z = z; this.yawDeg = yawDeg;
            this.r = r; this.g = g; this.b = b; this.ai = ai;
        }
    }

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
    private final List<float[]> colliders = new ArrayList<>();
    private final List<Pickup> pickups = new ArrayList<>();

    public GameRenderer(Listener listener, int initialMoney, int initialOrders) {
        this.listener = listener;
        this.money = initialMoney;
        this.ordersCompleted = initialOrders;
        generateCity();
        vehicles.add(new Vehicle(0f, 0f, 0f, 0.78f, 0.08f, 0.08f, false));        // 0 player car (red)
        vehicles.add(new Vehicle(39.8f, -20f, 0f, 0.12f, 0.30f, 0.85f, false));    // 1 parked blue
        vehicles.add(new Vehicle(-24f, -39.8f, 90f, 0.95f, 0.75f, 0.10f, false));  // 2 parked taxi yellow
        vehicles.add(new Vehicle(-75.8f, 42f, 0f, 0.12f, 0.65f, 0.25f, false));    // 3 parked green
        Vehicle ai = new Vehicle(36f, -36f, 0f, 0.55f, 0.20f, 0.75f, true);        // 4 AI traffic
        ai.aiWaypoint = 0;
        vehicles.add(ai);
        spawnPassenger();
        spawnDestination();
    }

    public int getMoney() { return money; }
    public int getOrders() { return ordersCompleted; }
    public List<float[]> getColliders() { return colliders; }

    public void requestToggleVehicle() { pendingToggleVehicle = true; }
    public void setSprintToggle(boolean value) { sprintToggle = value; }

    /** Context button: handbrake while driving, jump on foot. */
    public void actionButtonDown() {
        if (inVehicle) {
            inputHandbrake = true;
        } else {
            pendingJump = true;
        }
    }

    public void actionButtonUp() {
        inputHandbrake = false;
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
        float[] blockCenters = {-126f, -90f, -54f, -18f, 18f, 54f, 90f, 126f};
        float[][] palette = {
                {0.55f, 0.57f, 0.62f}, {0.68f, 0.60f, 0.52f}, {0.45f, 0.54f, 0.68f},
                {0.74f, 0.65f, 0.52f}, {0.62f, 0.52f, 0.48f}, {0.40f, 0.47f, 0.58f},
                {0.80f, 0.75f, 0.66f}, {0.50f, 0.50f, 0.50f},
        };

        addStatic(0f, -0.06f, 0f, 320f, 0.12f, 320f, 0f, 0.20f, 0.42f, 0.20f);
        for (float c : ROAD_CENTERS) {
            addStatic(c, 0.02f, 0f, 10f, 0.06f, 300f, 0f, 0.16f, 0.16f, 0.17f);
            addStatic(0f, 0.03f, c, 300f, 0.06f, 10f, 0f, 0.16f, 0.16f, 0.17f);
            for (float t = -140f; t <= 140f; t += 16f) {
                addStatic(c, 0.08f, t, 0.35f, 0.05f, 3f, 0f, 0.92f, 0.92f, 0.88f);
                addStatic(t, 0.09f, c, 3f, 0.05f, 0.35f, 0f, 0.92f, 0.92f, 0.88f);
            }
        }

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

        // Gas station at the (108, -108) intersection.
        addStatic(GAS_X, 0.25f, GAS_Z, 4f, 0.5f, 4f, 0f, 0.15f, 0.35f, 0.85f);
        addStatic(GAS_X, 2.4f, GAS_Z, 0.4f, 4.8f, 0.4f, 0f, 0.25f, 0.25f, 0.28f);
        addStatic(GAS_X, 5.2f, GAS_Z, 3.2f, 1.2f, 0.3f, 0f, 0.90f, 0.25f, 0.15f);
        for (float px : new float[]{-3.5f, 3.5f}) {
            for (float pz : new float[]{-3.5f, 3.5f}) {
                addStatic(GAS_X + px, 1.6f, GAS_Z + pz, 0.35f, 3.2f, 0.35f, 0f, 0.35f, 0.35f, 0.38f);
            }
        }
        addStatic(GAS_X, 3.4f, GAS_Z, 9f, 0.3f, 9f, 0f, 0.92f, 0.92f, 0.90f);

        for (int i = 0; i < 16; i++) {
            float c = ROAD_CENTERS[rnd.nextInt(ROAD_CENTERS.length)];
            float along = -140f + rnd.nextFloat() * 280f;
            float lane = (rnd.nextBoolean() ? -3f : 3f);
            if (rnd.nextBoolean()) {
                pickups.add(new Pickup(c + lane, along));
            } else {
                pickups.add(new Pickup(along, c + lane));
            }
        }
    }

    // --------------------------------------------------------------- missions

    private float[] pickRoadsidePoint() {
        float c = ROAD_CENTERS[missionRandom.nextInt(ROAD_CENTERS.length)];
        float along = -138f + missionRandom.nextFloat() * 276f;
        float off = missionRandom.nextBoolean() ? 6.2f : -6.2f;
        if (missionRandom.nextBoolean()) {
            float yaw = (float) Math.toDegrees(Math.atan2(-off, 0));
            return new float[]{c + off, along, yaw};
        } else {
            float yaw = (float) Math.toDegrees(Math.atan2(0, -off));
            return new float[]{along, c + off, yaw};
        }
    }

    private void spawnPassenger() {
        Vehicle active = vehicles.get(activeVehicle);
        float[] p = pickRoadsidePoint();
        for (int tries = 0; tries < 20; tries++) {
            if (Math.hypot(p[0] - active.x, p[1] - active.z) > 25f) break;
            p = pickRoadsidePoint();
        }
        passengerX = p[0];
        passengerZ = p[1];
        passengerYawDeg = p[2];
    }

    private void spawnDestination() {
        float[] p = pickRoadsidePoint();
        for (int tries = 0; tries < 20; tries++) {
            if (Math.hypot(p[0] - passengerX, p[1] - passengerZ) > 60f) break;
            p = pickRoadsidePoint();
        }
        destX = p[0];
        destZ = p[1];
        float dist = (float) Math.hypot(destX - passengerX, destZ - passengerZ);
        missionPayout = 300 + (int) (dist * 3f);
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
            "  float fog = clamp((vDist - 55.0) / 220.0, 0.0, 1.0);\n" +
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

        float[] pos = {
                -0.5f, -0.5f, 0.5f,   0.5f, -0.5f, 0.5f,   0.5f, 0.5f, 0.5f,   -0.5f, 0.5f, 0.5f,
                0.5f, -0.5f, -0.5f,  -0.5f, -0.5f, -0.5f,  -0.5f, 0.5f, -0.5f,   0.5f, 0.5f, -0.5f,
                0.5f, -0.5f, 0.5f,   0.5f, -0.5f, -0.5f,   0.5f, 0.5f, -0.5f,   0.5f, 0.5f, 0.5f,
                -0.5f, -0.5f, -0.5f,  -0.5f, -0.5f, 0.5f,  -0.5f, 0.5f, 0.5f,  -0.5f, 0.5f, -0.5f,
                -0.5f, 0.5f, 0.5f,   0.5f, 0.5f, 0.5f,   0.5f, 0.5f, -0.5f,  -0.5f, 0.5f, -0.5f,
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

    private Vehicle active() {
        return vehicles.get(activeVehicle);
    }

    private boolean isNearGasStation(float x, float z) {
        return Math.hypot(x - GAS_X, z - GAS_Z) < 7.0;
    }

    private void toggleVehicle() {
        if (inVehicle) {
            Vehicle v = active();
            // Taxi: pick up the waiting passenger instead of exiting.
            if (missionState == MISSION_PICKUP && !passengerInCar
                    && Math.hypot(v.x - passengerX, v.z - passengerZ) < 4.0
                    && Math.abs(v.speed) < 3f) {
                passengerInCar = true;
                missionState = MISSION_TO_DEST;
                return;
            }
            inVehicle = false;
            float latX = -(float) Math.cos(Math.toRadians(v.yawDeg));
            float latZ = (float) Math.sin(Math.toRadians(v.yawDeg));
            playerX = v.x + latX * 1.8f;
            playerZ = v.z + latZ * 1.8f;
            playerYawDeg = v.yawDeg;
            playerSpeed = 0f;
            jumpY = 0f;
            jumpVel = 0f;
        } else {
            int best = -1;
            float bestDist = 4.0f;
            for (int i = 0; i < vehicles.size(); i++) {
                Vehicle cand = vehicles.get(i);
                if (cand.ai) continue;
                float d = (float) Math.hypot(cand.x - playerX, cand.z - playerZ);
                if (d < bestDist) {
                    bestDist = d;
                    best = i;
                }
            }
            if (best >= 0) {
                activeVehicle = best;
                inVehicle = true;
                active().speed = 0f;
                playerYawDeg = active().yawDeg;
            }
        }
    }

    private boolean collides(float x, float z, float radius, int ignoreVehicle) {
        for (float[] c : colliders) {
            if (x + radius > c[0] && x - radius < c[1] && z + radius > c[2] && z - radius < c[3]) {
                return true;
            }
        }
        for (int i = 0; i < vehicles.size(); i++) {
            if (i == ignoreVehicle) continue;
            Vehicle o = vehicles.get(i);
            float rad = (float) Math.toRadians(o.yawDeg);
            float sin = (float) Math.abs(Math.sin(rad));
            float cos = (float) Math.abs(Math.cos(rad));
            float hx = sin * 2.25f + cos * 0.95f;
            float hz = cos * 2.25f + sin * 0.95f;
            if (x + radius > o.x - hx && x - radius < o.x + hx
                    && z + radius > o.z - hz && z - radius < o.z + hz) {
                return true;
            }
        }
        return false;
    }

    private float[] moveWithCollision(float x, float z, float dx, float dz, float radius, int ignoreVehicle) {
        float nx = clamp(x + dx, -WORLD_EDGE, WORLD_EDGE);
        float nz = clamp(z + dz, -WORLD_EDGE, WORLD_EDGE);
        if (!collides(nx, z, radius, ignoreVehicle)) x = nx;
        if (!collides(x, nz, radius, ignoreVehicle)) z = nz;
        return new float[]{x, z};
    }

    private static float angleDiff(float from, float to) {
        float diff = to - from;
        while (diff > 180f) diff -= 360f;
        while (diff < -180f) diff += 360f;
        return diff;
    }

    private void updateAiTraffic(float dt) {
        Vehicle ai = vehicles.get(4);
        float tx = AI_CORNERS[ai.aiWaypoint][0];
        float tz = AI_CORNERS[ai.aiWaypoint][1];
        float dx = tx - ai.x;
        float dz = tz - ai.z;
        if (Math.hypot(dx, dz) < 3.0) {
            ai.aiWaypoint = (ai.aiWaypoint + 1) % AI_CORNERS.length;
            tx = AI_CORNERS[ai.aiWaypoint][0];
            tz = AI_CORNERS[ai.aiWaypoint][1];
            dx = tx - ai.x;
            dz = tz - ai.z;
        }
        float px = inVehicle ? active().x : playerX;
        float pz = inVehicle ? active().z : playerZ;
        float desired = Math.hypot(ai.x - px, ai.z - pz) < 7.0 ? 0f : 9f;
        ai.speed += (desired - ai.speed) * Math.min(1f, dt * 2f);

        float targetYaw = (float) Math.toDegrees(Math.atan2(dx, dz));
        ai.yawDeg += angleDiff(ai.yawDeg, targetYaw) * Math.min(1f, dt * 2.5f);
        float rad = (float) Math.toRadians(ai.yawDeg);
        ai.x = clamp(ai.x + (float) Math.sin(rad) * ai.speed * dt, -WORLD_EDGE, WORLD_EDGE);
        ai.z = clamp(ai.z + (float) Math.cos(rad) * ai.speed * dt, -WORLD_EDGE, WORLD_EDGE);
        ai.wheelSpinDeg += ai.speed * dt * 57.29578f / 0.35f;
    }

    private void update(float dt) {
        if (pendingToggleVehicle) {
            pendingToggleVehicle = false;
            toggleVehicle();
        }
        if (pendingJump) {
            pendingJump = false;
            if (!inVehicle && jumpY <= 0f) jumpVel = 8.5f;
        }
        float steer = (inputRight ? 1f : 0f) - (inputLeft ? 1f : 0f);

        if (inVehicle) {
            Vehicle v = active();
            boolean throttle = inputForward || inputBack;

            // Refuel at the station.
            if (isNearGasStation(v.x, v.z) && Math.abs(v.speed) < 1.5f && v.fuel < 100f) {
                v.fuel = Math.min(100f, v.fuel + 30f * dt);
            }
            if (v.fuel > 0f && throttle && !inputHandbrake) {
                v.fuel = Math.max(0f, v.fuel - 0.45f * dt);
            }

            if (inputHandbrake) {
                float decel = 34f * dt;
                v.speed = Math.abs(v.speed) <= decel ? 0f : v.speed - Math.signum(v.speed) * decel;
            } else if (v.fuel <= 0f) {
                v.speed -= v.speed * 1.5f * dt;
            } else if (inputForward) {
                v.speed += 22f * dt;
            } else if (inputBack) {
                if (v.speed > 0.5f) {
                    v.speed -= 32f * dt;
                } else {
                    v.speed -= 12f * dt;
                }
            } else {
                v.speed -= v.speed * 1.2f * dt;
            }
            v.speed = clamp(v.speed, -14f, 48f);

            float dirSign = v.speed >= 0f ? 1f : -1f;
            float speedFactor = clamp(Math.abs(v.speed) / 10f, 0f, 1f);
            v.yawDeg -= steer * 72f * speedFactor * dirSign * dt;

            float rad = (float) Math.toRadians(v.yawDeg);
            float[] moved = moveWithCollision(v.x, v.z,
                    (float) Math.sin(rad) * v.speed * dt,
                    (float) Math.cos(rad) * v.speed * dt, 1.35f, activeVehicle);
            v.x = moved[0];
            v.z = moved[1];
            v.wheelSpinDeg += v.speed * dt * 57.29578f / 0.35f;
            playerX = v.x;
            playerZ = v.z;
            playerYawDeg = v.yawDeg;

            // Taxi delivery complete?
            if (missionState == MISSION_TO_DEST && passengerInCar
                    && Math.hypot(v.x - destX, v.z - destZ) < 4.5) {
                money += missionPayout;
                ordersCompleted++;
                passengerInCar = false;
                missionState = MISSION_PICKUP;
                spawnPassenger();
                spawnDestination();
            }
        } else {
            if (jumpY > 0f || jumpVel > 0f) {
                jumpY += jumpVel * dt;
                jumpVel -= 22f * dt;
                if (jumpY <= 0f) {
                    jumpY = 0f;
                    jumpVel = 0f;
                }
            }
            playerYawDeg -= steer * 150f * dt;
            float maxSpeed = sprintToggle ? 10f : 6.5f;
            float targetSpeed = inputForward ? maxSpeed : (inputBack ? -3f : 0f);
            playerSpeed += (targetSpeed - playerSpeed) * Math.min(1f, dt * 10f);
            float rad = (float) Math.toRadians(playerYawDeg);
            float[] moved = moveWithCollision(playerX, playerZ,
                    (float) Math.sin(rad) * playerSpeed * dt,
                    (float) Math.cos(rad) * playerSpeed * dt, 0.5f, -1);
            playerX = moved[0];
            playerZ = moved[1];
        }

        updateAiTraffic(dt);
        cameraYawOffsetRad *= Math.max(0f, 1f - 1.4f * dt);

        float checkX = inVehicle ? active().x : playerX;
        float checkZ = inVehicle ? active().z : playerZ;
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
        if (nowMs - lastHudMs < 200) return;
        lastHudMs = nowMs;

        snapOnFoot = !inVehicle;
        snapPlayerX = playerX;
        snapPlayerZ = playerZ;
        snapTargetX = (!passengerInCar) ? passengerX : destX;
        snapTargetZ = (!passengerInCar) ? passengerZ : destZ;
        float[][] snap = new float[vehicles.size()][3];
        for (int i = 0; i < vehicles.size(); i++) {
            Vehicle v = vehicles.get(i);
            snap[i][0] = v.x;
            snap[i][1] = v.z;
            snap[i][2] = v.ai ? 2f : (i == activeVehicle ? 1f : 0f);
        }
        snapVehicles = snap;

        if (listener == null) return;
        Vehicle active = active();
        int kmh = Math.round((inVehicle ? Math.abs(active.speed) : Math.abs(playerSpeed)) * 3.6f);
        String mode;
        if (inVehicle) {
            if (missionState == MISSION_PICKUP) {
                mode = "Заказ: подберите пассажира (метка на карте)";
            } else {
                mode = "Заказ: везите к золотой точке • $" + missionPayout;
            }
            if (isNearGasStation(active.x, active.z)) mode += " • АЗС: заправка";
            if (active.fuel <= 0f) mode += " • НЕТ ТОПЛИВА";
        } else {
            boolean nearCar = false;
            for (Vehicle v : vehicles) {
                if (!v.ai && Math.hypot(v.x - playerX, v.z - playerZ) < 4.0) { nearCar = true; break; }
            }
            mode = nearCar ? "Пешком • E — сесть в машину" : "Пешком";
        }
        listener.onStats(kmh, mode, money, Math.round(active.fuel), ordersCompleted);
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

    private void drawPerson(float x, float y, float z, float yawDeg, float sr, float sg, float sb) {
        setModel(x, y, z, yawDeg, 0f, 1f, 1f, 1f, parent);
        drawPart(parent, -0.16f, 0.45f, 0f, 0.22f, 0.9f, 0.24f, 0f, 0.16f, 0.20f, 0.45f);
        drawPart(parent, 0.16f, 0.45f, 0f, 0.22f, 0.9f, 0.24f, 0f, 0.16f, 0.20f, 0.45f);
        drawPart(parent, 0f, 1.25f, 0f, 0.62f, 0.7f, 0.30f, 0f, sr, sg, sb);
        drawPart(parent, -0.42f, 1.25f, 0f, 0.18f, 0.65f, 0.20f, 0f, 0.95f, 0.78f, 0.58f);
        drawPart(parent, 0.42f, 1.25f, 0f, 0.18f, 0.65f, 0.20f, 0f, 0.95f, 0.78f, 0.58f);
        drawPart(parent, 0f, 1.85f, 0f, 0.34f, 0.34f, 0.34f, 0f, 0.95f, 0.78f, 0.58f);
    }

    private void drawVehicle(Vehicle v, boolean drawPassenger) {
        setModel(v.x, 0f, v.z, v.yawDeg, 0f, 1f, 1f, 1f, parent);
        drawPart(parent, 0f, 0.62f, 0f, 1.8f, 0.7f, 4.5f, 0f, v.r, v.g, v.b);
        drawPart(parent, 0f, 1.22f, -0.25f, 1.55f, 0.6f, 2.3f, 0f, 0.08f, 0.14f, 0.22f);
        drawPart(parent, -0.6f, 0.72f, 2.26f, 0.4f, 0.2f, 0.08f, 0f, 1.0f, 0.92f, 0.55f);
        drawPart(parent, 0.6f, 0.72f, 2.26f, 0.4f, 0.2f, 0.08f, 0f, 1.0f, 0.92f, 0.55f);
        drawPart(parent, -0.6f, 0.72f, -2.26f, 0.4f, 0.2f, 0.08f, 0f, 0.85f, 0.10f, 0.12f);
        drawPart(parent, 0.6f, 0.72f, -2.26f, 0.4f, 0.2f, 0.08f, 0f, 0.85f, 0.10f, 0.12f);
        if (drawPassenger) {
            // Passenger head above the cabin so the ride reads visually.
            drawPart(parent, 0.35f, 1.62f, -0.25f, 0.32f, 0.32f, 0.32f, 0f, 0.95f, 0.78f, 0.58f);
        }
        float[][] wheelPos = {{-0.95f, 1.45f}, {0.95f, 1.45f}, {-0.95f, -1.45f}, {0.95f, -1.45f}};
        for (float[] wp : wheelPos) {
            drawPart(parent, wp[0], 0.35f, wp[1], 0.35f, 0.7f, 0.7f, v.wheelSpinDeg, 0.05f, 0.05f, 0.06f);
        }
    }

    private void render() {
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT | GLES20.GL_DEPTH_BUFFER_BIT);
        GLES20.glUseProgram(program);

        Matrix.perspectiveM(proj, 0, 65f, aspect, 0.1f, 600f);

        float targetX, targetY, targetZ, distance, height, headingDeg;
        if (inVehicle) {
            Vehicle v = active();
            targetX = v.x; targetY = 1.1f; targetZ = v.z;
            distance = 10f; height = 3.6f;
            headingDeg = v.yawDeg;
        } else {
            targetX = playerX; targetY = 1.3f + jumpY * 0.5f; targetZ = playerZ;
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

        for (BoxSpec b : staticBoxes) {
            drawBox(b.x, b.y, b.z, b.sx, b.sy, b.sz, b.yawDeg, b.r, b.g, b.b);
        }

        for (int i = 0; i < pickups.size(); i++) {
            Pickup p = pickups.get(i);
            if (p.taken) continue;
            float bob = 1.1f + (float) Math.sin(totalTime * 2.2f + i) * 0.25f;
            drawBox(p.x, bob, p.z, 0.9f, 0.9f, 0.9f, (totalTime * 90f + i * 40f) % 360f,
                    1.0f, 0.78f, 0.12f);
        }

        // Mission markers
        if (!passengerInCar) {
            drawPerson(passengerX, 0f, passengerZ, passengerYawDeg, 0.55f, 0.25f, 0.85f);
            float bob = 2.9f + (float) Math.sin(totalTime * 3f) * 0.3f;
            drawBox(passengerX, bob, passengerZ, 0.55f, 0.55f, 0.55f, (totalTime * 120f) % 360f,
                    1.0f, 0.85f, 0.15f);
        } else {
            drawBox(destX, 0.15f, destZ, 5.5f, 0.12f, 5.5f, 45f, 0.85f, 0.65f, 0.10f);
            for (int i = 0; i < 3; i++) {
                drawBox(destX, 2f + i * 3f, destZ, 1.0f, 1.6f, 1.0f,
                        (totalTime * 60f + i * 40f) % 360f, 1.0f, 0.85f, 0.15f);
            }
        }

        for (int i = 0; i < vehicles.size(); i++) {
            drawVehicle(vehicles.get(i), inVehicle && i == activeVehicle && passengerInCar);
        }

        if (!inVehicle) {
            drawPerson(playerX, jumpY, playerZ, playerYawDeg, 0.90f, 0.45f, 0.10f);
        }

        GLES20.glDisableVertexAttribArray(attribPos);
        GLES20.glDisableVertexAttribArray(attribNorm);
    }
}
