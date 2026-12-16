#include <cassert>
#include <iostream>

#include "greeter.hpp"

int main() {
  assert(app::greet("Ada") == "Bonjour, Ada !");
  std::cout << "ok\n";
  return 0;
}
