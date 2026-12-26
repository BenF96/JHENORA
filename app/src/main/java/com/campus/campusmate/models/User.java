package com.campus.campusmate.models;

import com.google.gson.annotations.SerializedName;

/**
 * User model class representing the 'users' table in Supabase.
 * Uses SerializedName to ensure exact mapping with database columns.
 */
public class User {

    public static final String ROLE_ADMIN = "admin";
    public static final String ROLE_FACULTY = "faculty";
    public static final String ROLE_STUDENT = "student";
    public static final String ROLE_ORGANIZATION = "organization";
    public static final String ROLE_LIVE_DISPLAY = "live_display";
    /** Admin-created staff/officer (Registrar, SSC President, ...); title in {@link #position}. */
    public static final String ROLE_STAFF = "staff";

    public static final String STATUS_PENDING = "pending";
    public static final String STATUS_APPROVED = "approved";
    public static final String STATUS_REJECTED = "rejected";

    @SerializedName("uid")
    private String uid;

    @SerializedName("email")
    private String email;

    @SerializedName("role")
    private String role;

    @SerializedName("first_name")
    private String firstName;

    @SerializedName("middle_name")
    private String middleName;

    @SerializedName("last_name")
    private String lastName;

    @SerializedName("department")
    private String department;

    @SerializedName("profile_image_url")
    private String profileImageUrl;

    @SerializedName("status")
    private String status;

    @SerializedName("email_verified")
    private boolean emailVerified;

    @SerializedName("created_at")
    private long createdAt;

    @SerializedName("updated_at")
    private Long updatedAt; // Use Long to allow nulls from DB

    @SerializedName("block")
    private String block;

    @SerializedName("year_level")
    private String yearLevel;

    @SerializedName("address")
    private String address;

    /** Path of the school ID photo in the private student-ids bucket; null if none was attached. */
    @SerializedName("id_image_path")
    private String idImagePath;

    /** Student ID number (YYYY-CAJ-XXX) read from the school ID; null if none was read. */
    @SerializedName("student_id_number")
    private String studentIdNumber;

    @SerializedName("profession")
    private String profession;

    @SerializedName("organization_name")
    private String organizationName;

    @SerializedName("organization_description")
    private String organizationDescription;

    @SerializedName("organization_id")
    private String organizationId;

    /** Admin-typed role title for staff/officer accounts (e.g. "Registrar"). */
    @SerializedName("position")
    private String position;

    /** Staff only: whether the admin allowed this account to post (to everyone). */
    @SerializedName("staff_can_post")
    private boolean staffCanPost;

    public User() {}

    public String getFullName() {
        StringBuilder name = new StringBuilder(firstName != null ? firstName : "");
        if (middleName != null && !middleName.isEmpty()) {
            name.append(" ").append(middleName);
        }
        if (lastName != null) {
            name.append(" ").append(lastName);
        }
        return name.toString().trim();
    }

    public boolean isAdmin() { return ROLE_ADMIN.equals(role); }
    public boolean isFaculty() { return ROLE_FACULTY.equals(role); }
    public boolean isStudent() { return ROLE_STUDENT.equals(role); }
    public boolean isOrganization() { return ROLE_ORGANIZATION.equals(role); }
    public boolean isLiveDisplay() { return ROLE_LIVE_DISPLAY.equals(role); }
    public boolean isApproved() { return STATUS_APPROVED.equals(status); }
    public boolean isPending() { return STATUS_PENDING.equals(status); }
    public boolean isStaff() { return ROLE_STAFF.equals(role); }
    public boolean canPost() {
        return isFaculty() || isOrganization() || isAdmin() || (isStaff() && staffCanPost);
    }

    /**
     * The role to show people: the admin-typed title for staff/officers (e.g. "Registrar"),
     * otherwise the system role, capitalized ("Faculty", "Live display").
     */
    public String getDisplayRole() {
        if (position != null && !position.trim().isEmpty()) return position.trim();
        if (role == null || role.isEmpty()) return "";
        String r = role.replace('_', ' ');
        return Character.toUpperCase(r.charAt(0)) + r.substring(1);
    }

    // Getters and Setters
    public String getUid() { return uid; }
    public void setUid(String uid) { this.uid = uid; }
    public String getEmail() { return email; }
    public void setEmail(String email) { this.email = email; }
    public String getRole() { return role; }
    public void setRole(String role) { this.role = role; }
    public String getFirstName() { return firstName; }
    public void setFirstName(String firstName) { this.firstName = firstName; }
    public String getMiddleName() { return middleName; }
    public void setMiddleName(String middleName) { this.middleName = middleName; }
    public String getLastName() { return lastName; }
    public void setLastName(String lastName) { this.lastName = lastName; }
    public String getDepartment() { return department; }
    public void setDepartment(String department) { this.department = department; }
    public String getProfileImageUrl() { return profileImageUrl; }
    public void setProfileImageUrl(String profileImageUrl) { this.profileImageUrl = profileImageUrl; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public boolean isEmailVerified() { return emailVerified; }
    public void setEmailVerified(boolean emailVerified) { this.emailVerified = emailVerified; }
    public long getCreatedAt() { return createdAt; }
    public void setCreatedAt(long createdAt) { this.createdAt = createdAt; }
    public Long getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Long updatedAt) { this.updatedAt = updatedAt; }
    public String getBlock() { return block; }
    public void setBlock(String block) { this.block = block; }
    public String getYearLevel() { return yearLevel; }
    public void setYearLevel(String yearLevel) { this.yearLevel = yearLevel; }
    public String getAddress() { return address; }
    public void setAddress(String address) { this.address = address; }
    public String getIdImagePath() { return idImagePath; }
    public void setIdImagePath(String idImagePath) { this.idImagePath = idImagePath; }
    public String getStudentIdNumber() { return studentIdNumber; }
    public void setStudentIdNumber(String studentIdNumber) { this.studentIdNumber = studentIdNumber; }
    public boolean hasIdImage() { return idImagePath != null && !idImagePath.isEmpty(); }
    public String getProfession() { return profession; }
    public void setProfession(String profession) { this.profession = profession; }
    public String getOrganizationName() { return organizationName; }
    public void setOrganizationName(String organizationName) { this.organizationName = organizationName; }
    public String getOrganizationDescription() { return organizationDescription; }
    public void setOrganizationDescription(String organizationDescription) { this.organizationDescription = organizationDescription; }
    public String getOrganizationId() { return organizationId; }
    public void setOrganizationId(String organizationId) { this.organizationId = organizationId; }
    public String getPosition() { return position; }
    public void setPosition(String position) { this.position = position; }
    public boolean isStaffCanPost() { return staffCanPost; }
    public void setStaffCanPost(boolean staffCanPost) { this.staffCanPost = staffCanPost; }
}
