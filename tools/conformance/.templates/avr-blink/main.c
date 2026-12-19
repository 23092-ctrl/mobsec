// demo — LED on pin 13 (PB5) of an ATmega328P, no Arduino library.
#include <avr/io.h>
#include <util/delay.h>

int main(void) {
    DDRB |= _BV(DDB5); // PB5 as output
    for (;;) {
        PORTB ^= _BV(PORTB5);
        _delay_ms(500);
    }
}
