package com.example;

import com.reposilite.journalist.Journalist;

/**
 * Builds greetings. Uses journalist, so compiling needs it on the classpath.
 *
 * @author Moritz Halbritter
 */
public final class Greeter {

	private Greeter() {
	}

	/**
	 * Greets the given name, e.g. {@code "world"} -> {@code "Hello, world!"}.
	 * @param name the name
	 * @param journalist the journalist to log the greeting to
	 * @return the greeting
	 */
	public static String greet(String name, Journalist journalist) {
		String greeting = "Hello, " + name + "!";
		journalist.getLogger().info(greeting);
		return greeting;
	}

}
