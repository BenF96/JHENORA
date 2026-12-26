package com.campus.campusmate.utils;

import java.text.Normalizer;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Decides whether text read from a photo of an ID belongs to a Romblon State University ID and
 * carries a given name. Tolerates case, accents and a few misread letters, since text recognition
 * on a photo is never perfect. This filters out mistakes; admins still review every ID.
 */
public final class StudentIdMatcher {

    /** Often left off, or printed differently, on an ID. */
    private static final Set<String> SUFFIXES = new HashSet<>(Arrays.asList("JR", "SR", "II", "III", "IV"));
    /** Shorter names are only matched as whole words: they occur inside too many other words. */
    private static final int MIN_JOINED_LENGTH = 5;

    /**
     * A student ID number, YYYY-CAJ-XXX (e.g. 2021-CAJ-001). Also accepts the letters that text
     * recognition confuses with digits, and missing or spaced-out dashes.
     */
    private static final Pattern ID_NUMBER = Pattern.compile(
            "(?<![A-Z0-9])([2Z][0OQ][0-9OQILSBZ]{2})" + "[^A-Z0-9]{0,3}" + "[CG]A[JI1L]"
                    + "[^A-Z0-9]{0,3}" + "([0-9OQILSBZ]{3})(?![A-Z0-9])");

    private StudentIdMatcher() {}

    /** Whether {@code idText} names the university. */
    public static boolean isSchoolId(String idText) {
        List<String> text = words(idText);
        // "Romblon" alone isn't enough: it is also in the address on other kinds of ID.
        return containsWord(text, "ROMBLON")
                && (containsWord(text, "UNIVERSITY") || containsWord(text, "STATE"));
    }

    /** Whether {@code line} has the "Romblon" of the university's name. */
    static boolean hasSchoolName(String line) {
        return containsWord(words(line), "ROMBLON");
    }

    /** The student ID number in {@code idText}, written as YYYY-CAJ-XXX, or null if there is none. */
    public static String findIdNumber(String idText) {
        if (idText == null) return null;
        Matcher matcher = ID_NUMBER.matcher(idText.toUpperCase(Locale.ROOT));
        return matcher.find() ? digits(matcher.group(1)) + "-CAJ-" + digits(matcher.group(2)) : null;
    }

    /**
     * A student ID number typed by the student, written as YYYY-CAJ-XXX, or null if it isn't one.
     * Upper or lower case and missing dashes are fine, but unlike {@link #findIdNumber} every digit
     * has to be right.
     */
    public static String normalizeIdNumber(String typed) {
        if (typed == null) return null;
        String plain = typed.toUpperCase(Locale.ROOT).replaceAll("[\\s\\-\u2010-\u2015]", "");
        return plain.matches("20[0-9]{2}CAJ[0-9]{3}")
                ? plain.substring(0, 4) + "-CAJ-" + plain.substring(7) : null;
    }

    private static String digits(String value) {
        return value.replace('O', '0').replace('Q', '0').replace('I', '1').replace('L', '1')
                .replace('S', '5').replace('B', '8').replace('Z', '2');
    }

    /** The department whose course is on the ID, as one of the app's department codes, or "". */
    static String findDepartment(String idText) {
        List<String> text = words(idText);
        if (text.contains("BTLED") || containsWord(text, "LIVELIHOOD")) return "BTLED";
        if (text.contains("BSED") || containsWord(text, "SECONDARY")) return "BSED";
        if (text.contains("BSIT")) return "BSIT";
        if (containsWord(text, "TECHNOLOGY")) {
            for (String word : text) {
                // The start of "Information" is easily lost to glare.
                if (word.endsWith("MATION") || containsWord(List.of(word), "INFORMATION")) return "BSIT";
            }
        }
        return "";
    }

    /**
     * Whether {@code idText} has the whole last name and at least one of the first names (IDs often
     * shorten or drop the others). A suffix such as "Jr." is ignored.
     */
    public static boolean hasName(String idText, String firstName, String lastName) {
        List<String> text = words(idText);
        String joinedText = String.join("", text);

        List<String> last = nameWords(lastName);
        boolean lastFound = !last.isEmpty();
        for (String word : last) lastFound &= containsWord(text, word);
        // "Dela Cruz" and "Delacruz" are the same name.
        if (!lastFound && !containsJoined(joinedText, String.join("", last))) return false;

        List<String> first = nameWords(firstName);
        for (String word : first) {
            // An initial would match almost any ID, unless it is all the student entered.
            if (word.length() == 1 && first.size() > 1) continue;
            if (containsWord(text, word)) return true;
        }
        return containsJoined(joinedText, String.join("", first));
    }

    private static boolean containsJoined(String joinedText, String name) {
        return name.length() >= MIN_JOINED_LENGTH && joinedText.contains(name);
    }

    private static boolean containsWord(List<String> text, String word) {
        int allowed = word.length() >= 8 ? 2 : word.length() >= 5 ? 1 : 0;
        for (String candidate : text) {
            if (Math.abs(candidate.length() - word.length()) <= allowed
                    && editDistance(candidate, word) <= allowed) return true;
        }
        return false;
    }

    private static List<String> nameWords(String name) {
        List<String> all = words(name);
        List<String> kept = new ArrayList<>(all);
        kept.removeAll(SUFFIXES);
        return kept.isEmpty() ? all : kept;
    }

    /** Upper-case A-Z words of {@code value}, without accents, and with look-alike digits as letters. */
    private static List<String> words(String value) {
        List<String> words = new ArrayList<>();
        if (value == null) return words;
        String plain = Normalizer.normalize(value, Normalizer.Form.NFD)
                .replaceAll("[\\p{M}'\u2019`]", "")
                .toUpperCase(Locale.ROOT)
                .replace('0', 'O').replace('1', 'I').replace('5', 'S').replace('8', 'B');
        for (String word : plain.split("[^A-Z]+")) {
            if (!word.isEmpty()) words.add(word);
        }
        return words;
    }

    /** Levenshtein distance: how many letters must be added, removed or replaced. */
    private static int editDistance(String a, String b) {
        int[] previous = new int[b.length() + 1];
        for (int j = 0; j <= b.length(); j++) previous[j] = j;
        for (int i = 1; i <= a.length(); i++) {
            int[] current = new int[b.length() + 1];
            current[0] = i;
            for (int j = 1; j <= b.length(); j++) {
                int replace = previous[j - 1] + (a.charAt(i - 1) == b.charAt(j - 1) ? 0 : 1);
                current[j] = Math.min(replace, Math.min(previous[j], current[j - 1]) + 1);
            }
            previous = current;
        }
        return previous[b.length()];
    }
}
