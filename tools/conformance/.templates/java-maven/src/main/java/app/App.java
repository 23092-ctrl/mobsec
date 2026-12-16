package app;

public final class App {
  public static String greet(String name) {
    return "Bonjour, " + name + " !";
  }

  public static void main(String[] args) {
    System.out.println(greet("demo"));
  }
}
