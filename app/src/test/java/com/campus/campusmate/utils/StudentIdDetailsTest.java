package com.campus.campusmate.utils;

import static org.junit.Assert.assertEquals;

import org.junit.Test;

public class StudentIdDetailsTest {

    private static final String HEADER = "Republic of the Philippines\nROMBLON\nSTATE UNIVERSITY\n"
            + "CAJIDIOCAN CAMPUS\nCajidiocan, Romblon\nSCHOOL of AGRICULTURE and\nENVIRONMENTAL SCIENCES\n";

    @Test
    public void readsWholeId() {
        check(HEADER + "2021-CAJ-001\nStudent ID No.\nJUAN P. DELA CRUZ\nName\nStudent Signature\n"
                + "B. S. in Information Technology", "2021-CAJ-001", "Juan", "P.", "Dela Cruz", "BSIT");
    }

    @Test
    public void readsNameWhenLabelIsOutOfOrder() {
        checkName(HEADER + "Name\nStudent ID No.\nMA. TERESA P. SANTOS-REYES\n2021-CAJ-001", "Ma. Teresa", "P.", "Santos-Reyes");
        checkName(HEADER + "Student Signature\nJ0SE P.PE\u00d1A", "Jose", "P.", "Pe\u00f1a");
    }

    @Test
    public void joinsNameReadAsTwoLines() {
        checkName(HEADER + "2021-CAJ-001\nJUAN P.\nDELA CRUZ\nName", "Juan", "P.", "Dela Cruz");
        checkName(HEADER + "JUAN P.\nCRUZ\nStudent Signature", "Juan", "P.", "Cruz");
        checkName(HEADER + "JUAN P.\nName", "", "", "");
        checkName("CRUZ, JUAN P.\nName", "Juan", "P.", "Cruz");
    }

    @Test
    public void splitsNames() {
        checkName("DELA CRUZ, JUAN CARLOS P.\nName", "Juan Carlos", "P.", "Dela Cruz");
        checkName("JUAN CARLOS DELA CRUZ\nName", "Juan Carlos", "", "Dela Cruz");
        checkName("JUAN P. CRUZ JR.\nName", "Juan", "P.", "Cruz Jr.");
        checkName("JUAN P. CRUZ, III\nName", "Juan", "P.", "Cruz III");
        checkName("JUAN CRUZ III\nName", "Juan", "", "Cruz III");
    }

    @Test
    public void leavesUncertainNamesEmpty() {
        checkName(null, "", "", "");
        checkName(HEADER + "Name\nStudent Signature", "", "", "");
        checkName(HEADER + "JUAN CRUZ", "", "", ""); // no label and nothing to tell it is a name
        checkName(HEADER + "JUAN P. CRUZ\nPEDRO S. REYES", "", "", ""); // which one?
    }

    @Test
    public void findsDepartment() {
        assertEquals("BSIT", StudentIdDetails.parse("B. S. in lnformation Technology").department);
        assertEquals("BSIT", StudentIdDetails.parse("B, S in m\u00e1tion Technology").department);
        assertEquals("BSED", StudentIdDetails.parse("Bachelor of Secondary Education").department);
        assertEquals("BTLED", StudentIdDetails.parse("Bachelor of Technology and Livelihood Education").department);
        assertEquals("", StudentIdDetails.parse(HEADER + "B. S. in Agriculture").department);
    }

    private static void checkName(String text, String first, String middle, String last) {
        StudentIdDetails details = StudentIdDetails.parse(text);
        assertEquals(first, details.firstName);
        assertEquals(middle, details.middleName);
        assertEquals(last, details.lastName);
    }

    private static void check(String text, String number, String first, String middle, String last, String department) {
        checkName(text, first, middle, last);
        assertEquals(number, StudentIdDetails.parse(text).idNumber);
        assertEquals(department, StudentIdDetails.parse(text).department);
    }
}
