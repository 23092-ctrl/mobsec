<?php
declare(strict_types=1);

namespace Tests;

use App\Greeter;
use PHPUnit\Framework\TestCase;

final class GreeterTest extends TestCase
{
    public function testGreet(): void
    {
        self::assertSame('Bonjour, Ada !', (new Greeter())->greet('Ada'));
    }
}
