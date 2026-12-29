package com.worktime901.openworldrp;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.view.View;

import java.util.List;

/** Top-down minimap: roads, buildings, vehicles, player and the current mission target. */
public class MinimapView extends View {

    private static final float WORLD_HALF = 150f;

    private final GameRenderer renderer;
    private final Paint bgPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint roadPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint buildingPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint borderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint gasPaint = new Paint(Paint.ANTI_ALIAS_FLAG);

    public MinimapView(Context context, GameRenderer renderer) {
        super(context);
        this.renderer = renderer;
        bgPaint.setColor(0xC818222E);
        roadPaint.setColor(0xFF8A939E);
        roadPaint.setStrokeWidth(3f);
        buildingPaint.setColor(0xFF5A636E);
        borderPaint.setColor(0xFFFFFFFF);
        borderPaint.setStyle(Paint.Style.STROKE);
        borderPaint.setStrokeWidth(2f);
        gasPaint.setColor(0xFF2E8CFF);
    }

    private float mapX(float worldX, float center, float scale) {
        return center + worldX * scale;
    }

    private float mapY(float worldZ, float center, float scale) {
        // World +Z points "down" the map so it matches the chase camera feel.
        return center + worldZ * scale;
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        int w = getWidth();
        int h = getHeight();
        if (w == 0 || h == 0) return;

        float size = Math.min(w, h);
        float left = (w - size) / 2f;
        float top = (h - size) / 2f;
        float cx = w / 2f;
        float cy = h / 2f;
        float scale = size / (WORLD_HALF * 2f);
        float radius = size * 0.09f;

        RectF bounds = new RectF(left, top, left + size, top + size);
        canvas.drawRoundRect(bounds, radius, radius, bgPaint);

        Path clip = new Path();
        clip.addRoundRect(bounds, radius, radius, Path.Direction.CW);
        canvas.save();
        canvas.clipPath(clip);

        // Roads
        for (float c : GameRenderer.ROAD_CENTERS) {
            float x = mapX(c, cx, scale);
            canvas.drawLine(x, top, x, top + size, roadPaint);
            float y = mapY(c, cy, scale);
            canvas.drawLine(left, y, left + size, y, roadPaint);
        }

        // Buildings
        List<float[]> colliders = renderer.getColliders();
        if (colliders != null) {
            for (float[] b : colliders) {
                canvas.drawRect(
                        mapX(b[0], cx, scale), mapY(b[2], cy, scale),
                        mapX(b[1], cx, scale), mapY(b[3], cy, scale),
                        buildingPaint);
            }
        }

        // Gas station
        canvas.drawCircle(mapX(GameRenderer.GAS_X, cx, scale),
                mapY(GameRenderer.GAS_Z, cy, scale), 4.5f, gasPaint);

        // Mission target (pulsing gold)
        float pulse = 6f + 2.5f * (float) Math.sin(System.currentTimeMillis() / 180.0);
        Paint targetPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        targetPaint.setColor(0xFFFFC61A);
        canvas.drawCircle(mapX(renderer.snapTargetX, cx, scale),
                mapY(renderer.snapTargetZ, cy, scale), pulse, targetPaint);

        // Vehicles: 0 = parked/free (red), 1 = active (blue), 2 = AI traffic (magenta)
        float[][] snap = renderer.snapVehicles;
        if (snap != null) {
            Paint vehiclePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
            for (float[] v : snap) {
                int code = (int) v[2];
                vehiclePaint.setColor(code == 1 ? 0xFF2E8CFF : (code == 2 ? 0xFFFF4DD8 : 0xFFE83A3A));
                canvas.drawCircle(mapX(v[0], cx, scale), mapY(v[1], cy, scale), 4f, vehiclePaint);
            }
        }

        // Player on foot
        if (renderer.snapOnFoot) {
            Paint playerPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
            playerPaint.setColor(0xFFFFFFFF);
            canvas.drawCircle(mapX(renderer.snapPlayerX, cx, scale),
                    mapY(renderer.snapPlayerZ, cy, scale), 4.5f, playerPaint);
        }

        canvas.restore();
        canvas.drawRoundRect(bounds, radius, radius, borderPaint);
    }
}
