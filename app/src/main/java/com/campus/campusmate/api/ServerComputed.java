package com.campus.campusmate.api;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Marks a model field the server computes (e.g. a PostgREST computed column such as
 * {@code view_count}). It is read from responses but never sent in request bodies, since
 * the table has no such column and PostgREST would reject the insert.
 */
@Retention(RetentionPolicy.RUNTIME)
@Target(ElementType.FIELD)
public @interface ServerComputed {
}
