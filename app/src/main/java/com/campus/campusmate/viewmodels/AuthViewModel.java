package com.campus.campusmate.viewmodels;

import android.app.Application;
import android.net.Uri;

import androidx.annotation.NonNull;
import androidx.lifecycle.MutableLiveData;

import com.campus.campusmate.base.BaseViewModel;
import com.campus.campusmate.models.User;
import com.campus.campusmate.repositories.UserRepository;
import com.campus.campusmate.services.LiveUpdates;
import com.campus.campusmate.services.RealtimeService;
import com.campus.campusmate.utils.SessionManager;
import com.campus.campusmate.utils.SupabaseStorage;

public class AuthViewModel extends BaseViewModel {

    private final UserRepository userRepo;
    private final SessionManager session;

    public final MutableLiveData<Boolean> loginSuccess = new MutableLiveData<>();
    public final MutableLiveData<Boolean> registerSuccess = new MutableLiveData<>();
    public final MutableLiveData<User> currentUser = new MutableLiveData<>();
    /** The school ID attached to the registration form, as a JPEG ready to upload; null if none. */
    public final MutableLiveData<byte[]> studentIdImage = new MutableLiveData<>();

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
     * Reads the picked ID (image or PDF) into {@link #studentIdImage}, so an unreadable file is
     * reported on the form rather than after the account has been created.
     */
    public void attachStudentId(Uri uri, Runnable onDone) {
        setLoading(true);
        SupabaseStorage.prepareStudentId(getApplication(), uri, new SupabaseStorage.BytesCallback() {
            @Override
            public void onSuccess(byte[] bytes) {
                studentIdImage.setValue(bytes);
                setLoading(false);
                onDone.run();
            }

            @Override
            public void onFailure(String errorMessage) {
                setError(errorMessage);
                onDone.run();
            }
        });
    }

    /** Registers a student with the ID attached through {@link #attachStudentId}. */
    public void registerStudent(String email, String password, User user) {
        setLoading(true);
        user.setRole(User.ROLE_STUDENT);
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
