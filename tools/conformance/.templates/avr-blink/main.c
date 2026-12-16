// demo — LED de la broche 13 (PB5) d'un ATmega328P, sans bibliothèque Arduino.
#include <avr/io.h>
#include <util/delay.h>

int main(void) {
    DDRB |= _BV(DDB5); // PB5 en sortie
    for (;;) {
        PORTB ^= _BV(PORTB5);
        _delay_ms(500);
    }
}
