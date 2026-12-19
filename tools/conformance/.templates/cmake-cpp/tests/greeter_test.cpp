#include <cassert>
#include <iostream>

#include "greeter.hpp"

int main() {
  assert(app::greet("Ada") == "Hello, Ada!");
  std::cout << "ok\n";
  return 0;
}
