package com.campus.campusmate.activities;

import android.Manifest;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.text.Editable;
import android.text.TextWatcher;
import android.view.LayoutInflater;
import android.view.View;
import android.widget.ArrayAdapter;
import android.widget.TextView;

import androidx.activity.result.ActivityResultLauncher;
import androidx.activity.result.PickVisualMediaRequest;
import androidx.activity.result.contract.ActivityResultContracts;
import androidx.lifecycle.ViewModelProvider;

import com.bumptech.glide.Glide;
import com.bumptech.glide.load.engine.DiskCacheStrategy;

import com.campus.campusmate.R;
import com.campus.campusmate.base.BaseActivity;
import com.campus.campusmate.databinding.ActivityRegisterBinding;
import com.campus.campusmate.models.User;
import com.campus.campusmate.utils.StudentIdDetails;
import com.campus.campusmate.utils.StudentIdMatcher;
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

    private final ActivityResultLauncher<Intent> takeIdPhoto = registerForActivityResult(
            new ActivityResultContracts.StartActivityForResult(), result -> {
                if (result.getResultCode() == RESULT_OK) {
                    attachId(Uri.fromFile(IdCameraActivity.captureFile(this)));
                }
            });

    /** Returns granted straight away when the permission is already held. */
    private final ActivityResultLauncher<String> requestCamera = registerForActivityResult(
            new ActivityResultContracts.RequestPermission(), granted -> {
                if (granted) takeIdPhoto.launch(new Intent(this, IdCameraActivity.class));
                else UiUtils.showCameraPermissionNeeded(binding.getRoot());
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

        binding.layoutStudentId.setVisibility(isStudent ? View.VISIBLE : View.GONE);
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
                            requestCamera.launch(Manifest.permission.CAMERA);
                        } else if (which == 1) {
                            pickIdImage.launch(new PickVisualMediaRequest.Builder()
                                    .setMediaType(ActivityResultContracts.PickVisualMedia.ImageOnly.INSTANCE)
                                    .build());
                        } else {
                            pickIdFile.launch(new String[]{"image/*", "application/pdf"});
                        }
                    } catch (ActivityNotFoundException e) {
                        showSnackbar(getString(R.string.student_id_no_picker));
                    }
                })
                .show();
    }

    private void attachId(Uri uri) {
        if (uri == null) return;
        // Don't leave a photo of someone's ID behind in the cache once it has been read.
        File capture = IdCameraActivity.captureFile(this);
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

    /** Fills in the form from the attached ID, leaving alone what the student typed themselves. */
    private void fillDetails(StudentIdDetails details) {
        StudentIdDetails before = viewModel.filledDetails;
        fill(binding.etFirstName, before.firstName, details.firstName);
        fill(binding.etMiddleName, before.middleName, details.middleName);
        fill(binding.etLastName, before.lastName, details.lastName);
        fill(binding.etStudentIdNumber, before.idNumber, details.idNumber);
        String department = binding.acDepartment.getText().toString();
        if (!details.department.isEmpty()
                && (department.isEmpty() || department.equals(before.department))) {
            binding.acDepartment.setText(details.department, false); // false keeps the list closed
        }
        viewModel.filledDetails = details;
        showSnackbar(getString(R.string.student_id_filled));
    }

    private static void fill(TextView field, String before, String value) {
        String current = field.getText().toString().trim();
        if (current.isEmpty() || current.equals(before)) field.setText(value);
    }

    /** Shows whether the typed student ID number is the one read from the attached ID. */
    private void showNumberCheck() {
        String onId = viewModel.studentIdNumber.getValue();
        binding.tvStudentIdNumber.setVisibility(onId != null ? View.VISIBLE : View.GONE);
        if (onId == null) return;

        String typed = StudentIdMatcher.normalizeIdNumber(binding.etStudentIdNumber.getText().toString());
        int message = typed == null ? R.string.student_id_number_check
                : typed.equals(onId) ? R.string.student_id_number_match
                : R.string.student_id_number_differs;
        binding.tvStudentIdNumber.setText(getString(message, onId));
        binding.tvStudentIdNumber.setTextColor(getColor(
                message == R.string.student_id_number_differs ? R.color.danger : R.color.text_primary));
    }

    @Override
    protected void setupObservers() {
        viewModel.studentIdImage.observe(this, this::showAttachedId);

        viewModel.studentIdNumber.observe(this, number -> showNumberCheck());

        viewModel.studentIdDetails.observe(this, event -> {
            StudentIdDetails details = event != null ? event.getContentIfNotHandled() : null;
            if (details != null) fillDetails(details);
        });

        // A dialog, since these explain what to fix and are too long for a snackbar.
        viewModel.studentIdError.observe(this, errorEvent -> {
            Integer message = errorEvent != null ? errorEvent.getContentIfNotHandled() : null;
            if (message != null) {
                new MaterialAlertDialogBuilder(this)
                        .setTitle(R.string.student_id_title)
                        .setMessage(message)
                        .setPositiveButton(android.R.string.ok, null)
                        .show();
            }
        });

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
        binding.etStudentIdNumber.addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {}

            @Override
            public void afterTextChanged(Editable s) {
                showNumberCheck();
            }
        });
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
            String idNumber = StudentIdMatcher.normalizeIdNumber(
                    binding.etStudentIdNumber.getText().toString());
            if (idNumber == null) {
                binding.etStudentIdNumber.requestFocus();
                UiUtils.showToast(this, getString(R.string.student_id_number_invalid));
                return;
            }
            if (year.isEmpty()) {
                UiUtils.showToast(this, "Year required");
                return;
            }
            if (viewModel.studentIdImage.getValue() == null) {
                UiUtils.showToast(this, getString(R.string.student_id_required));
                return;
            }
            user.setStudentIdNumber(idNumber);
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
