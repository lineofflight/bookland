package io.github.lineofflight.bookland;

/**
 * A registration group in a range snapshot.
 *
 * @param prefix GS1 prefix, {@code "978"} or {@code "979"}
 * @param group registration group digits such as {@code "0"} or {@code "627"}
 * @param name International ISBN Agency name of the registration group
 */
public record Group(String prefix, String group, String name) {}
