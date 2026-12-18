package com.campus.campusmate.api.dto;

import com.google.gson.annotations.SerializedName;

/** Body of the create-staff-account Edge Function (admin adds a staff member/officer). */
public class CreateStaffAccountRequest {

    /** Staff account that can post announcements/events visible to everyone. */
    public static final String ACCESS_POST_EVERYONE = "post_everyone";
    /** Staff account that can only read, like a student. */
    public static final String ACCESS_VIEW_ONLY = "view_only";
    /** A regular faculty account (faculty-only posts), with the typed role as profession. */
    public static final String ACCESS_FACULTY = "faculty";

    @SerializedName("email") public final String email;
    @SerializedName("password") public final String password;
    @SerializedName("first_name") public final String firstName;
    @SerializedName("middle_name") public final String middleName;
    @SerializedName("last_name") public final String lastName;
    /** Department name, or null for a campus-wide staff account. */
    @SerializedName("department") public final String department;
    /** The admin-typed role title, e.g. "Registrar". */
    @SerializedName("position") public final String position;
    /** One of the ACCESS_* constants. */
    @SerializedName("access") public final String access;

    public CreateStaffAccountRequest(String email, String password, String firstName,
                                     String middleName, String lastName, String department,
                                     String position, String access) {
        this.email = email;
        this.password = password;
        this.firstName = firstName;
        this.middleName = middleName;
        this.lastName = lastName;
        this.department = department;
        this.position = position;
        this.access = access;
    }
}
