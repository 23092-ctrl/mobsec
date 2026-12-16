package app;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.junit.jupiter.api.Test;

class AppTest {
  @Test
  void greets() {
    assertEquals("Bonjour, Ada !", App.greet("Ada"));
  }
}
