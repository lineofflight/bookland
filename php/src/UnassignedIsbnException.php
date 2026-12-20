<?php

declare(strict_types=1);

namespace LineOfFlight\Bookland;

/**
 * Thrown for a number shaped like an ISBN that lies outside the ranges the
 * International ISBN Agency has assigned, such as a 979-0 ISMN.
 */
final class UnassignedIsbnException extends BooklandException {}
