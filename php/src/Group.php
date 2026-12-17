<?php

declare(strict_types=1);

namespace LineOfFlight\Bookland;

/**
 * A registration group in a range snapshot, such as "979", "8" and "United States".
 */
final readonly class Group
{
    public function __construct(
        public string $prefix,
        public string $group,
        public string $name,
    ) {}
}
