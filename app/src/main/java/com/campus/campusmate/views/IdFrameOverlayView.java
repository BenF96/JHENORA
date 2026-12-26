package com.campus.campusmate.views;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.util.AttributeSet;
import android.view.View;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

/**
 * Dims the camera preview except for a card-shaped window that shows where to place an ID.
 * The window is always portrait, like the university's IDs.
 */
public class IdFrameOverlayView extends View {

    /** Height / width of a university ID in its plastic holder; wider than a bank card. */
    private static final float CARD_RATIO = 1.35f;
    private static final float MAX_WIDTH = 0.88f;
    private static final float MAX_HEIGHT = 0.58f;

    private final Paint dim = new Paint();
    private final Paint border = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path outside = new Path();
    private final RectF frame = new RectF();
    private final float corner;

    public IdFrameOverlayView(Context context, @Nullable AttributeSet attrs) {
        super(context, attrs);
        float density = getResources().getDisplayMetrics().density;
        corner = 16 * density;
        dim.setColor(Color.argb(150, 0, 0, 0));
        border.setColor(Color.WHITE);
        border.setStyle(Paint.Style.STROKE);
        border.setStrokeWidth(4 * density);
    }

    /** Sets the color of the window's outline. */
    public void setFrameColor(int color) {
        border.setColor(color);
        invalidate();
    }

    /** The card window as fractions (0-1) of this view's width and height. */
    public RectF getFrameFraction() {
        return new RectF(frame.left / getWidth(), frame.top / getHeight(),
                frame.right / getWidth(), frame.bottom / getHeight());
    }

    @Override
    protected void onSizeChanged(int w, int h, int oldW, int oldH) {
        super.onSizeChanged(w, h, oldW, oldH);
        updateFrame(w, h);
    }

    private void updateFrame(int w, int h) {
        float width = Math.min(w * MAX_WIDTH, h * MAX_HEIGHT / CARD_RATIO);
        float height = width * CARD_RATIO;
        float left = (w - width) / 2f;
        float top = (h - height) / 2f;
        frame.set(left, top, left + width, top + height);
        outside.reset();
        outside.setFillType(Path.FillType.EVEN_ODD);
        outside.addRect(0, 0, w, h, Path.Direction.CW);
        outside.addRoundRect(frame, corner, corner, Path.Direction.CW);
    }

    @Override
    protected void onDraw(@NonNull Canvas canvas) {
        super.onDraw(canvas);
        canvas.drawPath(outside, dim);
        canvas.drawRoundRect(frame, corner, corner, border);
    }
}
