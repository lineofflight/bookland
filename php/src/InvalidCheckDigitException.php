<?php

declare(strict_types=1);

namespace LineOfFlight\Bookland;

use Throwable;

final class InvalidCheckDigitException extends BooklandException
{
    public function __construct(
        public readonly string $given,
        public readonly string $corrected,
        public readonly string $isbn13,
        ?string $message = null,
        int $code = 0,
        ?Throwable $previous = null,
    ) {
        parent::__construct(
            $message ?? sprintf('Invalid check digit for %s (expected %s)', $given, $corrected),
            $code,
            $previous,
        );
    }
}
