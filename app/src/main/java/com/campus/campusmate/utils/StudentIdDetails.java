package com.campus.campusmate.utils;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * The student's details printed on a school ID, used to fill in the registration form. A detail
 * that can't be told with reasonable certainty is empty, so the student types it instead.
 */
public final class StudentIdDetails {

    /** Nothing read yet. */
    public static final StudentIdDetails EMPTY = new StudentIdDetails("", new String[]{"", "", ""}, "");

    /** Student ID number, as YYYY-CAJ-XXX. */
    public final String idNumber;
    public final String firstName;
    /** Usually just the initial: that is all the ID shows. */
    public final String middleName;
    public final String lastName;
    /** One of the app's department codes. */
    public final String department;

    /** The line under the name on the ID. */
    private static final Pattern NAME_LABEL = Pattern.compile("(?i)\\s*names?\\s*[:.]?\\s*");
    private static final Pattern NAME_LINE = Pattern.compile("[\\p{L}'\u2019.,\\- ]+");
    private static final Pattern INITIAL = Pattern.compile("\\p{L}\\.?");
    /** Printed on the ID, but never part of a name line. */
    private static final Set<String> OTHER_WORDS = new HashSet<>(Arrays.asList(
            "REPUBLIC", "PHILIPPINES", "ROMBLON", "STATE", "UNIVERSITY", "CAMPUS", "CAJIDIOCAN",
            "SCHOOL", "COLLEGE", "INSTITUTE", "DEPARTMENT", "AGRICULTURE", "ENVIRONMENTAL", "SCIENCES",
            "SCIENCE", "STUDENT", "SIGNATURE", "NAME", "ID", "NO", "BACHELOR", "INFORMATION",
            "TECHNOLOGY", "EDUCATION", "SECONDARY", "LIVELIHOOD", "BSIT", "BTLED", "BSED", "OF", "IN", "AND"));
    private static final Set<String> SUFFIXES = new HashSet<>(Arrays.asList("JR", "SR", "II", "III", "IV"));
    /** Start a last name of several words, as in "Dela Cruz". */
    private static final Set<String> PARTICLES = new HashSet<>(Arrays.asList(
            "DE", "DEL", "DELA", "DELOS", "DELAS", "LA", "LOS", "LAS", "SAN", "SANTA", "STA"));

    private StudentIdDetails(String idNumber, String[] name, String department) {
        this.idNumber = idNumber;
        this.firstName = name[0];
        this.middleName = name[1];
        this.lastName = name[2];
        this.department = department;
    }

    /** Picks the details out of the text recognized on an ID. */
    public static StudentIdDetails parse(String idText) {
        if (idText == null) return EMPTY;
        String number = StudentIdMatcher.findIdNumber(idText);
        return new StudentIdDetails(number != null ? number : "", splitName(findNameLine(idText)),
                StudentIdMatcher.findDepartment(idText));
    }

    private static String findNameLine(String idText) {
        List<String> lines = joinSplitNames(idText.split("\n"));
        // The name is printed right above its label.
        for (int i = 1; i < lines.size(); i++) {
            if (NAME_LABEL.matcher(lines.get(i)).matches() && isName(lines.get(i - 1))) return lines.get(i - 1);
        }
        // The label was missed or read out of order: accept the only line written like a name.
        String found = null;
        for (String line : lines) {
            if (!isName(line) || !(line.contains(",") || hasMiddleInitial(line))) continue;
            if (found != null) return "";
            found = line;
        }
        return found != null ? found : "";
    }

    /** Puts a name back on one line if it was read as two, split after the middle initial. */
    private static List<String> joinSplitNames(String[] lines) {
        List<String> joined = new ArrayList<>();
        for (int i = 0; i < lines.length; i++) {
            List<String> words = tokens(lines[i]);
            boolean endsInInitial = words.size() > 1 && !lines[i].contains(",")
                    && INITIAL.matcher(words.get(words.size() - 1)).matches();
            if (endsInInitial && i + 1 < lines.length && isName(lines[i] + " " + lines[i + 1])) {
                joined.add(lines[i] + " " + lines[++i]);
            } else {
                joined.add(lines[i]);
            }
        }
        return joined;
    }

    private static boolean isName(String line) {
        if (!NAME_LINE.matcher(fixDigits(line)).matches()) return false;
        int realWords = 0;
        for (String word : tokens(line)) {
            String plain = plain(word);
            if (OTHER_WORDS.contains(plain)) return false;
            if (plain.length() > 1) realWords++;
        }
        return realWords >= 2;
    }

    private static boolean hasMiddleInitial(String line) {
        return middleInitial(tokens(line)) > 0;
    }

    /** Position of an initial with names on both sides, or -1. */
    private static int middleInitial(List<String> words) {
        for (int i = words.size() - 2; i > 0; i--) {
            if (INITIAL.matcher(words.get(i)).matches()) return i;
        }
        return -1;
    }

    /** First, middle and last name in {@code line}: "Juan P. Dela Cruz" or "Dela Cruz, Juan P.". */
    private static String[] splitName(String line) {
        int comma = line.indexOf(',');
        if (comma > 0 && !SUFFIXES.contains(plain(line.substring(comma + 1)))) {
            List<String> given = tokens(line.substring(comma + 1));
            String middle = "";
            int end = given.size() - 1;
            if (end > 0 && INITIAL.matcher(given.get(end)).matches()) middle = given.remove(end);
            return new String[]{join(given), join(tokens(middle)), join(tokens(line.substring(0, comma)))};
        }

        List<String> words = tokens(line);
        if (words.size() < 2) return new String[]{"", "", ""};
        int initial = middleInitial(words);
        if (initial > 0) {
            return new String[]{join(words.subList(0, initial)), join(words.subList(initial, initial + 1)),
                    join(words.subList(initial + 1, words.size()))};
        }
        int last = words.size() - 1;
        if (last > 1 && SUFFIXES.contains(plain(words.get(last)))) last--;
        while (last > 1 && PARTICLES.contains(plain(words.get(last - 1)))) last--;
        return new String[]{join(words.subList(0, last)), "", join(words.subList(last, words.size()))};
    }

    private static List<String> tokens(String line) {
        List<String> tokens = new ArrayList<>();
        // "P.CRUZ" is an initial and a name with the space missed.
        for (String token : fixDigits(line).replace(".", ". ").replace(',', ' ').trim().split("\\s+")) {
            if (!plain(token).isEmpty()) tokens.add(token);
        }
        return tokens;
    }

    /** Digits don't occur in names, so any are misread letters. */
    private static String fixDigits(String line) {
        return line.replace('0', 'O').replace('1', 'I').replace('5', 'S').replace('8', 'B');
    }

    private static String plain(String word) {
        return word.toUpperCase(Locale.ROOT).replaceAll("[^\\p{L}]", "");
    }

    /** Joins {@code words} in title case, as names are usually typed. */
    private static String join(List<String> words) {
        StringBuilder name = new StringBuilder();
        for (String word : words) {
            if (name.length() > 0) name.append(' ');
            String plain = plain(word);
            if (SUFFIXES.contains(plain) && plain.startsWith("I")) {
                name.append(plain);
                continue;
            }
            boolean start = true;
            for (char c : word.toCharArray()) {
                name.append(start ? Character.toUpperCase(c) : Character.toLowerCase(c));
                start = c == '-';
            }
        }
        return name.toString();
    }
}
