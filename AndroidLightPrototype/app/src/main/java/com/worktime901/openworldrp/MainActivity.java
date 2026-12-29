package com.worktime901.openworldrp;

import android.app.Activity;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.media.AudioManager;
import android.media.ToneGenerator;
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

    private static final String PREFS = "owrp_light";

    private GLSurfaceView glView;
    private GameRenderer renderer;
    private TextView hudView;
    private MinimapView minimapView;
    private float lastTouchX;
    private float lastTouchY;
    private boolean sprintOn;

    private ToneGenerator toneGenerator;
    private int lastMoney;
    private boolean moneyInitialized;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        SharedPreferences prefs = getSharedPreferences(PREFS, MODE_PRIVATE);
        int savedMoney = prefs.getInt("money", 25000);
        int savedOrders = prefs.getInt("orders", 0);
        lastMoney = savedMoney;

        FrameLayout root = new FrameLayout(this);

        renderer = new GameRenderer(this, savedMoney, savedOrders);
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
        hudView.setText("$" + savedMoney);
        FrameLayout.LayoutParams hudParams = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT);
        hudParams.gravity = Gravity.TOP | Gravity.START;
        hudParams.setMargins(24, 18, 0, 0);
        root.addView(hudView, hudParams);

        // Minimap (top-right)
        float density = getResources().getDisplayMetrics().density;
        minimapView = new MinimapView(this, renderer);
        FrameLayout.LayoutParams minimapParams = new FrameLayout.LayoutParams(
                (int) (132 * density), (int) (132 * density));
        minimapParams.gravity = Gravity.TOP | Gravity.END;
        minimapParams.setMargins(0, 14, 14, 0);
        root.addView(minimapView, minimapParams);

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
        Button jumpBtn = controlButton("⬆");
        Button sprintBtn = controlButton("Бег");

        bindHold(leftBtn, () -> renderer.inputLeft = true, () -> renderer.inputLeft = false);
        bindHold(rightBtn, () -> renderer.inputRight = true, () -> renderer.inputRight = false);
        bindHold(gasBtn, () -> renderer.inputForward = true, () -> renderer.inputForward = false);
        bindHold(brakeBtn, () -> renderer.inputBack = true, () -> renderer.inputBack = false);
        bindHold(jumpBtn, renderer::actionButtonDown, renderer::actionButtonUp);
        actionBtn.setOnClickListener(v -> renderer.requestToggleVehicle());
        sprintBtn.setOnClickListener(v -> {
            sprintOn = !sprintOn;
            renderer.setSprintToggle(sprintOn);
            sprintBtn.setText(sprintOn ? "Бег ON" : "Бег");
        });

        controls.addView(leftBtn);
        controls.addView(rightBtn);
        View spacer = new View(this);
        spacer.setLayoutParams(new LinearLayout.LayoutParams(0, 1, 1f));
        controls.addView(spacer);
        controls.addView(gasBtn);
        controls.addView(brakeBtn);
        controls.addView(jumpBtn);
        controls.addView(sprintBtn);
        controls.addView(actionBtn);

        FrameLayout.LayoutParams controlsParams = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT);
        controlsParams.gravity = Gravity.BOTTOM;
        root.addView(controls, controlsParams);

        // Start menu overlay
        LinearLayout menu = new LinearLayout(this);
        menu.setOrientation(LinearLayout.VERTICAL);
        menu.setGravity(Gravity.CENTER);
        menu.setBackgroundColor(Color.argb(228, 8, 10, 18));
        menu.setPadding(40, 40, 40, 40);

        TextView title = new TextView(this);
        title.setText("OpenWorld RP");
        title.setTextColor(Color.WHITE);
        title.setTextSize(34f);
        title.setGravity(Gravity.CENTER);
        menu.addView(title);

        TextView subtitle = new TextView(this);
        subtitle.setText("Полная лёгкая версия: большой город, такси-заказы,\nтопливо и АЗС, трафик, миникарта.");
        subtitle.setTextColor(Color.rgb(190, 200, 215));
        subtitle.setTextSize(15f);
        subtitle.setGravity(Gravity.CENTER);
        menu.addView(subtitle);

        Button playBtn = new Button(this);
        playBtn.setText("ИГРАТЬ");
        playBtn.setTextSize(20f);
        LinearLayout.LayoutParams playParams = new LinearLayout.LayoutParams(
                (int) (220 * density), (int) (60 * density));
        playParams.topMargin = (int) (24 * density);
        playParams.gravity = Gravity.CENTER_HORIZONTAL;
        playBtn.setLayoutParams(playParams);
        playBtn.setOnClickListener(v -> menu.setVisibility(View.GONE));
        menu.addView(playBtn);

        TextView help = new TextView(this);
        help.setText("▲▼ — вперёд/тормоз • ◀▶ — руль • E — сесть/выйти и подобрать пассажира\n"
                + "⬆ — прыжок (пешком) / ручник (в машине) • Бег — спринт\n"
                + "Свайп по экрану — камера • Золотая метка на карте — цель заказа");
        help.setTextColor(Color.rgb(160, 170, 185));
        help.setTextSize(13f);
        help.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams helpParams = new LinearLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT);
        helpParams.topMargin = (int) (18 * density);
        help.setLayoutParams(helpParams);
        menu.addView(help);

        root.addView(menu, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT));

        setContentView(root);
    }

    private Button controlButton(String text) {
        float density = getResources().getDisplayMetrics().density;
        Button button = new Button(this);
        button.setText(text);
        button.setTextSize(20f);
        button.setTextColor(Color.WHITE);
        button.setBackgroundColor(Color.argb(135, 10, 10, 14));
        button.setMinWidth((int) (62 * density));
        button.setMinHeight((int) (64 * density));
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(
                (int) (66 * density), (int) (72 * density));
        params.setMargins(4, 0, 4, 0);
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
    public void onStats(int speedKmh, String mode, int money, int fuelPercent, int ordersCompleted) {
        boolean earned = moneyInitialized && money > lastMoney;
        lastMoney = money;
        moneyInitialized = true;
        if (earned) beep();
        runOnUiThread(() -> {
            if (hudView != null) {
                hudView.setText("$" + money + "   •   " + speedKmh + " km/h   •   ⛽ " + fuelPercent + "%\n"
                        + mode + "   •   Заказы: " + ordersCompleted);
            }
            if (minimapView != null) minimapView.invalidate();
        });
    }

    private void beep() {
        try {
            if (toneGenerator == null) {
                toneGenerator = new ToneGenerator(AudioManager.STREAM_MUSIC, 80);
            }
            toneGenerator.startTone(ToneGenerator.TONE_PROP_BEEP, 140);
        } catch (Exception ignored) {
            // Audio is cosmetic; never let it break the game.
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (glView != null) glView.onResume();
    }

    @Override
    protected void onPause() {
        if (glView != null) glView.onPause();
        if (renderer != null) {
            getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                    .putInt("money", renderer.getMoney())
                    .putInt("orders", renderer.getOrders())
                    .apply();
        }
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        if (toneGenerator != null) {
            try {
                toneGenerator.release();
            } catch (Exception ignored) {
            }
            toneGenerator = null;
        }
        super.onDestroy();
    }
}
