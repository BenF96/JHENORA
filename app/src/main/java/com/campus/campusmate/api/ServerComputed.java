package com.campus.campusmate.api;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Marks a model field the server computes (e.g. a PostgREST computed column such as
 * {@code view_count}, or the archive columns a trigger stamps). It is read from responses
 * but never sent in request bodies: PostgREST rejects inserts naming a computed column.
 */
@Retention(RetentionPolicy.RUNTIME)
@Target(ElementType.FIELD)
public @interface ServerComputed {
}
