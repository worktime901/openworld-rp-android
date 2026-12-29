package com.worktime901.openworldrp;

import android.app.Activity;
import android.graphics.Color;
import android.opengl.GLSurfaceView;
import android.os.Bundle;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

public class MainActivity extends Activity implements GameRenderer.Listener {

    private GLSurfaceView glView;
    private GameRenderer renderer;
    private TextView hudView;
    private float lastTouchX;
    private float lastTouchY;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        FrameLayout root = new FrameLayout(this);

        renderer = new GameRenderer(this);
        glView = new GLSurfaceView(this);
        glView.setEGLContextClientVersion(2);
        glView.setRenderer(renderer);
        glView.setRenderMode(GLSurfaceView.RENDERMODE_CONTINUOUSLY);
        glView.setOnTouchListener((view, event) -> {
            int action = event.getActionMasked();
            if (action == MotionEvent.ACTION_DOWN) {
                lastTouchX = event.getX();
                lastTouchY = event.getY();
                return true;
            }
            if (action == MotionEvent.ACTION_MOVE) {
                float dx = event.getX() - lastTouchX;
                float dy = event.getY() - lastTouchY;
                lastTouchX = event.getX();
                lastTouchY = event.getY();
                renderer.addCameraOffset(dx * 0.005f, dy * 0.003f);
                return true;
            }
            return action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL;
        });
        root.addView(glView, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT));

        // HUD (top-left)
        hudView = new TextView(this);
        hudView.setTextColor(Color.WHITE);
        hudView.setTextSize(17f);
        hudView.setShadowLayer(4f, 2f, 2f, Color.BLACK);
        hudView.setText("$25000");
        FrameLayout.LayoutParams hudParams = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT);
        hudParams.gravity = Gravity.TOP | Gravity.START;
        hudParams.setMargins(24, 18, 0, 0);
        root.addView(hudView, hudParams);

        // Touch controls (bottom)
        LinearLayout controls = new LinearLayout(this);
        controls.setOrientation(LinearLayout.HORIZONTAL);
        controls.setGravity(Gravity.BOTTOM);
        controls.setPadding(18, 10, 18, 22);

        Button leftBtn = controlButton("◀");
        Button rightBtn = controlButton("▶");
        Button gasBtn = controlButton("▲");
        Button brakeBtn = controlButton("▼");
        Button actionBtn = controlButton("E");

        bindHold(leftBtn, () -> renderer.inputLeft = true, () -> renderer.inputLeft = false);
        bindHold(rightBtn, () -> renderer.inputRight = true, () -> renderer.inputRight = false);
        bindHold(gasBtn, () -> renderer.inputForward = true, () -> renderer.inputForward = false);
        bindHold(brakeBtn, () -> renderer.inputBack = true, () -> renderer.inputBack = false);
        actionBtn.setOnClickListener(v -> renderer.requestToggleVehicle());

        controls.addView(leftBtn);
        controls.addView(rightBtn);
        View spacer = new View(this);
        spacer.setLayoutParams(new LinearLayout.LayoutParams(0, 1, 1f));
        controls.addView(spacer);
        controls.addView(gasBtn);
        controls.addView(brakeBtn);
        controls.addView(actionBtn);

        FrameLayout.LayoutParams controlsParams = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT);
        controlsParams.gravity = Gravity.BOTTOM;
        root.addView(controls, controlsParams);

        setContentView(root);
    }

    private Button controlButton(String text) {
        float density = getResources().getDisplayMetrics().density;
        Button button = new Button(this);
        button.setText(text);
        button.setTextSize(22f);
        button.setTextColor(Color.WHITE);
        button.setBackgroundColor(Color.argb(135, 10, 10, 14));
        button.setMinWidth((int) (64 * density));
        button.setMinHeight((int) (64 * density));
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(
                (int) (72 * density), (int) (72 * density));
        params.setMargins(6, 0, 6, 0);
        button.setLayoutParams(params);
        return button;
    }

    private void bindHold(Button button, Runnable onDown, Runnable onUp) {
        button.setOnTouchListener((view, event) -> {
            int action = event.getActionMasked();
            if (action == MotionEvent.ACTION_DOWN) {
                onDown.run();
                return true;
            }
            if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                onUp.run();
                return true;
            }
            return false;
        });
    }

    @Override
    public void onStats(int speedKmh, String mode, int money) {
        runOnUiThread(() -> {
            if (hudView != null) {
                hudView.setText("$" + money + "   •   " + speedKmh + " km/h   •   " + mode);
            }
        });
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (glView != null) glView.onResume();
    }

    @Override
    protected void onPause() {
        if (glView != null) glView.onPause();
        super.onPause();
    }
}
