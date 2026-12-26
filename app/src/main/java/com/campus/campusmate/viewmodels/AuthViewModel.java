package com.campus.campusmate.viewmodels;

import android.app.Application;
import android.net.Uri;

import androidx.annotation.NonNull;
import androidx.annotation.StringRes;
import androidx.lifecycle.MutableLiveData;

import com.campus.campusmate.R;
import com.campus.campusmate.base.BaseViewModel;
import com.campus.campusmate.models.User;
import com.campus.campusmate.repositories.UserRepository;
import com.campus.campusmate.services.LiveUpdates;
import com.campus.campusmate.services.RealtimeService;
import com.campus.campusmate.utils.Event;
import com.campus.campusmate.utils.SessionManager;
import com.campus.campusmate.utils.StudentIdDetails;
import com.campus.campusmate.utils.StudentIdMatcher;
import com.campus.campusmate.utils.StudentIdReader;
import com.campus.campusmate.utils.SupabaseStorage;

public class AuthViewModel extends BaseViewModel {

    private final UserRepository userRepo;
    private final SessionManager session;

    public final MutableLiveData<Boolean> loginSuccess = new MutableLiveData<>();
    public final MutableLiveData<Boolean> registerSuccess = new MutableLiveData<>();
    public final MutableLiveData<User> currentUser = new MutableLiveData<>();
    /**
     * The school ID attached to the registration form, as a JPEG ready to upload; null if none.
     * Only ever holds an image that was recognized as a school ID.
     */
    public final MutableLiveData<byte[]> studentIdImage = new MutableLiveData<>();
    /** Why the school ID was refused, as a string resource. */
    public final MutableLiveData<Event<Integer>> studentIdError = new MutableLiveData<>();
    /** Student ID number read from {@link #studentIdImage}, as YYYY-CAJ-XXX. */
    public final MutableLiveData<String> studentIdNumber = new MutableLiveData<>();
    /** Details just read from a newly attached ID, to fill in the form with. */
    public final MutableLiveData<Event<StudentIdDetails>> studentIdDetails = new MutableLiveData<>();
    /** What the form was last filled in with, to tell it from what the student typed. */
    public StudentIdDetails filledDetails = StudentIdDetails.EMPTY;
    /** Text printed on {@link #studentIdImage}. Kept in memory only. */
    private String studentIdText = "";

    public AuthViewModel(@NonNull Application application) {
        super(application);
        userRepo = UserRepository.getInstance();
        userRepo.init(application);
        session = new SessionManager(application);
    }

    public void login(String email, String password) {
        setLoading(true);
        userRepo.loginUser(email, password, new UserRepository.OnLoginListener() {
            @Override
            public void onSuccess(User user) {
                session.saveSession(user);
                currentUser.postValue(user);
                setLoading(false);
                loginSuccess.postValue(true);
                RealtimeService.start(getApplication());
                LiveUpdates.restart();
            }

            @Override
            public void onError(String message) {
                setError(message);
            }
        });
    }

    /**
     * Reads the picked ID (image or PDF) and, if it is recognized as a school ID, attaches it as
     * {@link #studentIdImage}. Otherwise reports why and keeps any ID attached earlier.
     *
     * @param onDone called once {@code uri} is no longer needed
     */
    public void attachStudentId(Uri uri, Runnable onDone) {
        setLoading(true);
        SupabaseStorage.prepareStudentId(getApplication(), uri, new SupabaseStorage.BytesCallback() {
            @Override
            public void onSuccess(byte[] bytes) {
                onDone.run();
                checkStudentId(bytes);
            }

            @Override
            public void onFailure(String errorMessage) {
                setError(errorMessage);
                onDone.run();
            }
        });
    }

    private void setStudentIdError(@StringRes int message) {
        studentIdError.setValue(new Event<>(message));
        setLoading(false);
    }

    private void checkStudentId(byte[] jpeg) {
        StudentIdReader.read(jpeg, new StudentIdReader.Callback() {
            @Override
            public void onRead(String text) {
                if (text.trim().isEmpty()) {
                    setStudentIdError(R.string.student_id_unreadable);
                } else if (!StudentIdMatcher.isSchoolId(text)) {
                    setStudentIdError(R.string.student_id_not_school);
                } else if (StudentIdMatcher.findIdNumber(text) == null) {
                    setStudentIdError(R.string.student_id_no_number);
                } else {
                    studentIdText = text;
                    studentIdNumber.setValue(StudentIdMatcher.findIdNumber(text));
                    studentIdImage.setValue(jpeg);
                    studentIdDetails.setValue(new Event<>(StudentIdDetails.parse(text)));
                    setLoading(false);
                }
            }

            @Override
            public void onFailure() {
                setStudentIdError(R.string.student_id_check_failed);
            }
        });
    }

    /**
     * Registers a student with the ID attached through {@link #attachStudentId}. No account is
     * created unless the student's name and the student ID number they typed are on that ID.
     */
    public void registerStudent(String email, String password, User user) {
        if (studentIdImage.getValue() == null) {
            setStudentIdError(R.string.student_id_required);
            return;
        }
        String typedNumber = StudentIdMatcher.normalizeIdNumber(user.getStudentIdNumber());
        if (typedNumber == null) {
            setStudentIdError(R.string.student_id_number_invalid);
            return;
        }
        if (!typedNumber.equals(studentIdNumber.getValue())) {
            setStudentIdError(R.string.student_id_number_mismatch);
            return;
        }
        if (!StudentIdMatcher.hasName(studentIdText, user.getFirstName(), user.getLastName())) {
            setStudentIdError(R.string.student_id_name_mismatch);
            return;
        }
        setLoading(true);
        user.setRole(User.ROLE_STUDENT);
        user.setStudentIdNumber(typedNumber);
        userRepo.registerUser(email, password, user, studentIdImage.getValue(), new UserRepository.OnCompleteListener() {
            @Override
            public void onSuccess() {
                setLoading(false);
                registerSuccess.postValue(true);
            }

            @Override
            public void onError(String message) {
                setError(message);
            }
        });
    }

    public void registerFaculty(String email, String password, User user) {
        setLoading(true);
        user.setRole(User.ROLE_FACULTY);
        userRepo.registerUser(email, password, user, null, new UserRepository.OnCompleteListener() {
            @Override
            public void onSuccess() {
                setLoading(false);
                registerSuccess.postValue(true);
            }

            @Override
            public void onError(String message) {
                setError(message);
            }
        });
    }

    public void logout() {
        RealtimeService.stop(getApplication());
        userRepo.logout();
        LiveUpdates.restart(); // signed out: closes the live connection
    }

    public boolean isLoggedIn() {
        return session.isLoggedIn();
    }

    public SessionManager getSession() {
        return session;
    }
}
