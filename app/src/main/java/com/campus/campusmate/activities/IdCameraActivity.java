package com.campus.campusmate.activities;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Matrix;
import android.graphics.Rect;
import android.graphics.RectF;
import android.os.Bundle;
import android.util.Size;
import android.view.LayoutInflater;
import android.view.View;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.camera.core.Camera;
import androidx.camera.core.CameraSelector;
import androidx.camera.core.ImageCapture;
import androidx.camera.core.ImageCaptureException;
import androidx.camera.core.ImageProxy;
import androidx.camera.core.Preview;
import androidx.camera.core.TorchState;
import androidx.camera.core.UseCaseGroup;
import androidx.camera.core.ViewPort;
import androidx.camera.core.resolutionselector.ResolutionSelector;
import androidx.camera.core.resolutionselector.ResolutionStrategy;
import androidx.camera.lifecycle.ProcessCameraProvider;
import androidx.core.content.ContextCompat;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;

import com.campus.campusmate.R;
import com.campus.campusmate.base.BaseActivity;
import com.campus.campusmate.databinding.ActivityIdCameraBinding;
import com.campus.campusmate.utils.UiUtils;
import com.google.common.util.concurrent.ListenableFuture;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import timber.log.Timber;

/**
 * Camera for photographing a school ID during registration. A card-shaped frame shows where to
 * place the ID, and only the framed area is saved, to {@link #captureFile}. Finishes with
 * {@link #RESULT_OK} once the photo is saved. The caller must already hold the CAMERA permission.
 */
public class IdCameraActivity extends BaseActivity<ActivityIdCameraBinding> {

    private static final String STATE_PORTRAIT_CARD = "portrait_card";
    /** Kept around the frame so a slightly misaligned ID isn't cut off. */
    private static final float CROP_MARGIN = 0.03f;
    /** About 5 MP: enough for small print without holding a full-size photo in memory. */
    private static final Size CAPTURE_SIZE = new Size(2560, 1920);

    private final ExecutorService executor = Executors.newSingleThreadExecutor();
    private ImageCapture imageCapture;
    @Nullable private Camera camera;

    /** Where the photo is saved. Fixed, so the caller can still find it after process death. */
    public static File captureFile(Context context) {
        return new File(new File(context.getCacheDir(), "camera"), "student_id_capture.jpg");
    }

    @Override
    protected void onCreate(@Nullable Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        if (savedInstanceState != null) {
            binding.overlay.setPortraitCard(savedInstanceState.getBoolean(STATE_PORTRAIT_CARD));
        }
    }

    @Override
    protected void onSaveInstanceState(@NonNull Bundle outState) {
        super.onSaveInstanceState(outState);
        outState.putBoolean(STATE_PORTRAIT_CARD, binding.overlay.isPortraitCard());
    }

    @Override
    protected ActivityIdCameraBinding inflateBinding(LayoutInflater inflater) {
        return ActivityIdCameraBinding.inflate(inflater);
    }

    @Override
    protected void setupViews() {
        ViewCompat.setOnApplyWindowInsetsListener(binding.controls, (v, insets) -> {
            Insets bars = insets.getInsets(WindowInsetsCompat.Type.systemBars()
                    | WindowInsetsCompat.Type.displayCutout());
            v.setPadding(bars.left, bars.top, bars.right, bars.bottom);
            return insets;
        });
        binding.btnClose.setOnClickListener(v -> finish());
        binding.btnRotateFrame.setOnClickListener(v ->
                binding.overlay.setPortraitCard(!binding.overlay.isPortraitCard()));
        binding.btnFlash.setOnClickListener(v -> toggleTorch());
        binding.btnCapture.setOnClickListener(v -> capture());
        // The preview's size, needed to match the photo to the frame, is known after layout.
        binding.preview.post(this::startCamera);
    }

    @Override
    protected void setupObservers() {
        // No ViewModel: the photo is handed back to the registration form.
    }

    private void startCamera() {
        ListenableFuture<ProcessCameraProvider> future = ProcessCameraProvider.getInstance(this);
        future.addListener(() -> {
            if (isFinishing() || isDestroyed()) return;
            try {
                bindCamera(future.get());
            } catch (Exception e) {
                // No usable camera, or another app is holding it.
                Timber.e(e, "Could not start the ID camera");
                closeWithError(R.string.id_camera_unavailable);
            }
        }, ContextCompat.getMainExecutor(this));
    }

    private void bindCamera(ProcessCameraProvider provider) throws Exception {
        CameraSelector selector = provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA)
                ? CameraSelector.DEFAULT_BACK_CAMERA : CameraSelector.DEFAULT_FRONT_CAMERA;

        Preview preview = new Preview.Builder().build();
        preview.setSurfaceProvider(binding.preview.getSurfaceProvider());
        imageCapture = new ImageCapture.Builder()
                .setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY)
                .setResolutionSelector(new ResolutionSelector.Builder()
                        .setResolutionStrategy(new ResolutionStrategy(CAPTURE_SIZE,
                                ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER))
                        .build())
                .build();

        // The shared viewport makes the photo's crop rect match exactly what the preview shows.
        UseCaseGroup.Builder group = new UseCaseGroup.Builder().addUseCase(preview).addUseCase(imageCapture);
        ViewPort viewPort = binding.preview.getViewPort();
        if (viewPort != null) group.setViewPort(viewPort);

        provider.unbindAll();
        camera = provider.bindToLifecycle(this, selector, group.build());
        binding.btnCapture.setEnabled(true);
        if (camera.getCameraInfo().hasFlashUnit()) {
            binding.btnFlash.setVisibility(View.VISIBLE);
            camera.getCameraInfo().getTorchState().observe(this, state ->
                    binding.btnFlash.setSelected(state == TorchState.ON));
        }
    }

    private void toggleTorch() {
        if (camera == null) return;
        Integer state = camera.getCameraInfo().getTorchState().getValue();
        camera.getCameraControl().enableTorch(state == null || state != TorchState.ON);
    }

    private void capture() {
        if (imageCapture == null) return;
        setBusy(true);
        RectF frame = binding.overlay.getFrameFraction();
        File file = captureFile(getApplicationContext());
        imageCapture.takePicture(executor, new ImageCapture.OnImageCapturedCallback() {
            @Override
            public void onCaptureSuccess(@NonNull ImageProxy image) {
                boolean saved = false;
                try (ImageProxy photo = image) {
                    save(cropToFrame(photo, frame), file);
                    saved = true;
                } catch (IOException | RuntimeException | OutOfMemoryError e) {
                    Timber.e(e, "Could not save the ID photo");
                }
                boolean ok = saved;
                runOnUiThread(() -> onCaptureFinished(ok, file));
            }

            @Override
            public void onError(@NonNull ImageCaptureException e) {
                Timber.e(e, "ID photo capture failed");
                runOnUiThread(() -> onCaptureFinished(false, file));
            }
        });
    }

    private void onCaptureFinished(boolean saved, File file) {
        if (isFinishing() || isDestroyed()) {
            // Closed or rotated meanwhile: nobody will read it, so don't leave an ID in the cache.
            file.delete();
            return;
        }
        if (saved) {
            setResult(RESULT_OK);
            finish();
        } else {
            setBusy(false);
            showSnackbar(getString(R.string.id_camera_failed));
        }
    }

    private void setBusy(boolean busy) {
        binding.btnCapture.setEnabled(!busy);
        binding.btnRotateFrame.setEnabled(!busy);
        binding.progress.setVisibility(busy ? View.VISIBLE : View.GONE);
    }

    private void closeWithError(int message) {
        UiUtils.showLongToast(this, getString(message));
        finish();
    }

    /** Upright copy of the framed part of {@code image}. {@code frame} is in preview fractions. */
    private static Bitmap cropToFrame(ImageProxy image, RectF frame) {
        Bitmap full = image.toBitmap();
        Rect visible = image.getCropRect(); // the part the preview showed, before rotation
        Matrix rotate = new Matrix();
        rotate.postRotate(image.getImageInfo().getRotationDegrees());
        Bitmap shown = Bitmap.createBitmap(full, visible.left, visible.top,
                visible.width(), visible.height(), rotate, true);
        if (shown != full) full.recycle();

        int w = shown.getWidth();
        int h = shown.getHeight();
        int left = Math.max(0, Math.round((frame.left - CROP_MARGIN) * w));
        int top = Math.max(0, Math.round((frame.top - CROP_MARGIN) * h));
        int right = Math.min(w, Math.round((frame.right + CROP_MARGIN) * w));
        int bottom = Math.min(h, Math.round((frame.bottom + CROP_MARGIN) * h));
        Bitmap card = Bitmap.createBitmap(shown, left, top, right - left, bottom - top);
        if (card != shown) shown.recycle();
        return card;
    }

    private static void save(Bitmap bitmap, File file) throws IOException {
        File dir = file.getParentFile();
        if (dir != null && !dir.exists() && !dir.mkdirs()) throw new IOException("Can't create " + dir);
        try (FileOutputStream out = new FileOutputStream(file)) {
            // High quality: the form compresses it once more before uploading.
            if (!bitmap.compress(Bitmap.CompressFormat.JPEG, 95, out)) throw new IOException("Encoding failed");
        } finally {
            bitmap.recycle();
        }
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        executor.shutdown();
    }
}
