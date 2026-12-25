package com.campus.campusmate.activities;

import android.content.ActivityNotFoundException;
import android.graphics.Color;
import android.net.Uri;
import android.view.LayoutInflater;
import android.view.View;
import android.widget.ArrayAdapter;

import androidx.activity.result.ActivityResultLauncher;
import androidx.activity.result.PickVisualMediaRequest;
import androidx.activity.result.contract.ActivityResultContracts;
import androidx.core.content.FileProvider;
import androidx.lifecycle.ViewModelProvider;

import com.bumptech.glide.Glide;
import com.bumptech.glide.load.engine.DiskCacheStrategy;

import com.campus.campusmate.R;
import com.campus.campusmate.base.BaseActivity;
import com.campus.campusmate.databinding.ActivityRegisterBinding;
import com.campus.campusmate.models.User;
import com.campus.campusmate.utils.UiUtils;
import com.campus.campusmate.viewmodels.AuthViewModel;
import com.google.android.material.dialog.MaterialAlertDialogBuilder;

import java.io.File;

public class RegisterActivity extends BaseActivity<ActivityRegisterBinding> {

    private AuthViewModel viewModel;
    private String selectedRole = User.ROLE_STUDENT;

    private final ActivityResultLauncher<PickVisualMediaRequest> pickIdImage = registerForActivityResult(
            new ActivityResultContracts.PickVisualMedia(), this::attachId);

    private final ActivityResultLauncher<String[]> pickIdFile = registerForActivityResult(
            new ActivityResultContracts.OpenDocument(), this::attachId);

    private final ActivityResultLauncher<Uri> takeIdPhoto = registerForActivityResult(
            new ActivityResultContracts.TakePicture(), saved -> {
                if (Boolean.TRUE.equals(saved)) attachId(idCaptureUri());
            });

    @Override
    protected ActivityRegisterBinding inflateBinding(LayoutInflater inflater) {
        return ActivityRegisterBinding.inflate(inflater);
    }

    @Override
    protected void setupViews() {
        viewModel = new ViewModelProvider(this).get(AuthViewModel.class);

        setupDropdowns();
        setupRoleToggle();
        setupListeners();
        UiUtils.setupPasswordToggle(binding.btnTogglePassword, binding.etPassword);
        UiUtils.setupPasswordToggle(binding.btnToggleConfirmPassword, binding.etConfirmPassword);
    }

    private void setupDropdowns() {
        String[] depts = getResources().getStringArray(R.array.departments);
        ArrayAdapter<String> deptAdapter = new ArrayAdapter<>(this,
                android.R.layout.simple_dropdown_item_1line, depts);
        binding.acDepartment.setAdapter(deptAdapter);

        String[] years = getResources().getStringArray(R.array.year_levels);
        ArrayAdapter<String> yearAdapter = new ArrayAdapter<>(this,
                android.R.layout.simple_dropdown_item_1line, years);
        binding.acYear.setAdapter(yearAdapter);
    }

    private void setupRoleToggle() {
        binding.btnStudent.setOnClickListener(v -> switchRole(User.ROLE_STUDENT));
        binding.btnFaculty.setOnClickListener(v -> switchRole(User.ROLE_FACULTY));
        switchRole(User.ROLE_STUDENT);
    }

    private void switchRole(String role) {
        selectedRole = role;
        boolean isStudent = User.ROLE_STUDENT.equals(role);

        binding.layoutStudentExtras.setVisibility(isStudent ? View.VISIBLE : View.GONE);
        binding.layoutFacultyExtras.setVisibility(isStudent ? View.GONE : View.VISIBLE);

        binding.btnStudent.setBackgroundColor(isStudent ? getColor(R.color.surface) : Color.TRANSPARENT);
        binding.btnStudent.setTextColor(isStudent ? getColor(R.color.text_primary) : getColor(R.color.text_secondary));

        binding.btnFaculty.setBackgroundColor(isStudent ? Color.TRANSPARENT : getColor(R.color.surface));
        binding.btnFaculty.setTextColor(isStudent ? getColor(R.color.text_secondary) : getColor(R.color.text_primary));
    }

    private void showIdOptions() {
        String[] options = {
                getString(R.string.student_id_camera),
                getString(R.string.student_id_gallery),
                getString(R.string.student_id_file)};
        new MaterialAlertDialogBuilder(this)
                .setTitle(R.string.student_id_title)
                .setItems(options, (dialog, which) -> {
                    try {
                        if (which == 0) {
                            idCaptureFile().getParentFile().mkdirs();
                            takeIdPhoto.launch(idCaptureUri());
                        } else if (which == 1) {
                            pickIdImage.launch(new PickVisualMediaRequest.Builder()
                                    .setMediaType(ActivityResultContracts.PickVisualMedia.ImageOnly.INSTANCE)
                                    .build());
                        } else {
                            pickIdFile.launch(new String[]{"image/*", "application/pdf"});
                        }
                    } catch (ActivityNotFoundException e) {
                        showSnackbar(getString(which == 0
                                ? R.string.profile_photo_camera_unavailable
                                : R.string.student_id_no_picker));
                    }
                })
                .show();
    }

    /** Fixed location, so the result still resolves if the app is killed while the camera is open. */
    private File idCaptureFile() {
        return new File(new File(getCacheDir(), "camera"), "student_id_capture.jpg");
    }

    private Uri idCaptureUri() {
        return FileProvider.getUriForFile(this, getPackageName() + ".fileprovider", idCaptureFile());
    }

    private void attachId(Uri uri) {
        if (uri == null) return;
        // Don't leave a photo of someone's ID behind in the cache once it has been read.
        File capture = idCaptureFile();
        viewModel.attachStudentId(uri, () -> capture.delete());
    }

    private void showAttachedId(byte[] image) {
        boolean attached = image != null;
        binding.ivStudentId.setVisibility(attached ? View.VISIBLE : View.GONE);
        binding.btnAttachId.setText(attached ? R.string.student_id_change : R.string.student_id_attach);
        if (attached) {
            Glide.with(this).load(image).diskCacheStrategy(DiskCacheStrategy.NONE)
                    .fitCenter().into(binding.ivStudentId);
        }
    }

    @Override
    protected void setupObservers() {
        viewModel.studentIdImage.observe(this, this::showAttachedId);

        viewModel.isLoading.observe(this, loading -> {
            binding.progressBar.setVisibility(loading ? View.VISIBLE : View.GONE);
            binding.btnRegister.setEnabled(!loading);
            binding.btnAttachId.setEnabled(!loading);
        });

        viewModel.registerSuccess.observe(this, success -> {
            if (Boolean.TRUE.equals(success)) {
                UiUtils.showLongToast(this, getString(R.string.success_registration));
                finish();
            }
        });

        viewModel.errorMessage.observe(this, errorEvent -> {
            String error = errorEvent != null ? errorEvent.getContentIfNotHandled() : null;
            if (error != null) UiUtils.showSnackbar(binding.getRoot(), error);
        });
    }

    private void setupListeners() {
        binding.btnRegister.setOnClickListener(v -> attemptRegister());
        binding.btnAttachId.setOnClickListener(v -> showIdOptions());
        binding.tvLogin.setOnClickListener(v -> finish());
        binding.btnBack.setOnClickListener(v -> onBackPressed());
    }

    private void attemptRegister() {
        String firstName = binding.etFirstName.getText().toString().trim();
        String middleName = binding.etMiddleName.getText().toString().trim();
        String lastName = binding.etLastName.getText().toString().trim();
        String dept = binding.acDepartment.getText().toString();
        String email = binding.etEmail.getText().toString().trim();
        String password = binding.etPassword.getText().toString();
        String confirmPassword = binding.etConfirmPassword.getText().toString();

        if (firstName.isEmpty()) {
            UiUtils.showToast(this, "First name required");
            return;
        }
        if (lastName.isEmpty()) {
            UiUtils.showToast(this, "Last name required");
            return;
        }
        if (dept.isEmpty()) {
            UiUtils.showToast(this, "Department required");
            return;
        }

        User user = new User();
        user.setFirstName(firstName);
        user.setMiddleName(middleName);
        user.setLastName(lastName);
        user.setDepartment(dept);
        user.setRole(selectedRole);

        if (User.ROLE_STUDENT.equals(selectedRole)) {
            String year = binding.acYear.getText().toString();
            String block = binding.etBlock.getText().toString().trim();
            if (year.isEmpty()) {
                UiUtils.showToast(this, "Year required");
                return;
            }
            if (viewModel.studentIdImage.getValue() == null) {
                UiUtils.showToast(this, getString(R.string.student_id_required));
                return;
            }
            user.setYearLevel(year);
            user.setBlock(block);
        } else {
            String prof = binding.etProfession.getText().toString().trim();
            if (prof.isEmpty()) {
                UiUtils.showToast(this, "Profession required");
                return;
            }
            user.setProfession(prof);
        }

        if (email.isEmpty()) {
            UiUtils.showToast(this, "Email required");
            return;
        }
        if (password.length() < 8) {
            UiUtils.showToast(this, "Password too short");
            return;
        }
        if (!password.equals(confirmPassword)) {
            UiUtils.showToast(this, "Passwords mismatch");
            return;
        }

        if (User.ROLE_STUDENT.equals(selectedRole)) {
            viewModel.registerStudent(email, password, user);
        } else {
            viewModel.registerFaculty(email, password, user);
        }
    }
}
