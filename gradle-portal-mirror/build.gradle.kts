plugins {
    java
}

group = "com.example"
version = "0.0.1-SNAPSHOT"

// The portal redirects artifacts it doesn't host to Maven Central. With Central blackholed, Gradle fails
// on the refused redirect instead of trying the next repository. Only a portal mirror gets past it:
//
//   journalist ──► Central mirror (404) ──► portal ──► Central (refused) ✗
//              ──► Central mirror (404) ──► portal mirror (404) ──► maven.reposilite.com ✓
repositories {
    mavenCentral()
    gradlePluginPortal()
    maven("https://maven.reposilite.com/releases")
}

dependencies {
    // Not on Maven Central or the portal
    implementation("com.reposilite:journalist:1.0.12")
}

tasks.withType<JavaCompile>().configureEach {
    options.release = 25
}
