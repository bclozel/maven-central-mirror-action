# Maven Central proxying

GitHub Actions to route Maven and Gradle builds through a Maven Central mirror.

## `maven-central-mirror`

Makes all later Maven and Gradle builds in the job download Maven Central artifacts from a mirror.

```
Maven  ──► MAVEN_ARGS / MAVEN_CONFIG --global-settings maven-central-mirror.settings.xml ──┐
mvnw   ──► MVNW_REPOURL (Maven distribution) ─────────────────────────────────────────────────┼──► mirror ──► Maven Central
Gradle ──► ~/.gradle/init.d/maven-central-mirror.init.gradle ────────────────────────────────┘
```

| Input      | Description                                          |
|------------|------------------------------------------------------|
| `url`      | Mirror base URL, e.g. `https://repo.example.com/central` |
| `username` | Mirror username                                      |
| `password` | Mirror password or token                             |

### Maven Wrapper

Use an [Apache Maven Wrapper](https://maven.apache.org/tools/wrapper/) 3.2.0 or newer. Takari's `io.takari:maven-wrapper` can't download Maven from the mirror, use [`seed-takari-wrapper`](#seed-takari-wrapper) for it:

* 0.2.x - 0.4.x ignore `MVNW_REPOURL` and download Maven from Central.
* 0.5.x download a hardcoded Maven 3.6.x from the mirror, ignoring `distributionUrl` in `.mvn/wrapper/maven-wrapper.properties`.
* If `maven-wrapper.jar` isn't committed, `mvnw` downloads it from `wrapperUrl` in `maven-wrapper.properties`, if set, instead of the mirror.

Check the version in the `mvnw` header:

```
# Apache Maven Wrapper startup batch script, version 3.3.4   ← supported
# Maven2 Start Up Batch script                               ← Takari
```

The mirror settings reach Maven through `MAVEN_CONFIG` or `MAVEN_ARGS`, depending on how Maven is started:

| Launcher                                                                   | Reads          | Needs Maven |
|----------------------------------------------------------------------------|----------------|-------------|
| `mvnw` with `maven-wrapper.jar` (Takari, Apache `bin`, `script`, `source`) | `MAVEN_CONFIG` | any         |
| `mvnw` without jar (Apache `only-script`, default since 3.3.0)             | `MAVEN_ARGS`   | 3.9.0+      |
| `mvn`                                                                      | `MAVEN_ARGS`   | 3.9.0+      |

Older Maven ignores `MAVEN_ARGS`, so its builds bypass the mirror. `distributionType` in `maven-wrapper.properties` shows the type.

Update the wrapper, keeping the Maven version from `.mvn/wrapper/maven-wrapper.properties`:

```bash
./mvnw -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper
```

This replaces `mvnw`, `mvnw.cmd` and `maven-wrapper.properties`, and deletes `.mvn/wrapper/maven-wrapper.jar`. It switches to `only-script`, unless `maven-wrapper.properties` sets another `distributionType`. If the Maven version is older than 3.9.0, add `-Dmaven=<version>`, e.g. `-Dmaven=3.9.11`.

## `seed-takari-wrapper`

Pre-installs Maven distributions from the mirror for Takari wrapper jars, so they don't download Maven themselves. Takari skips the download if the zip is already in its cache:

```
distribution-urls ──► mirror ──► ~/.m2/wrapper/dists/<name>/<md5(url) in base 32>/<zip> ◄── mvnw (Takari jar)
```

| Input               | Default                         | Description                                                    |
|---------------------|---------------------------------|----------------------------------------------------------------|
| `distribution-urls` | required                        | `distributionUrl` values from `maven-wrapper.properties`, one per line |
| `url`               | `MAVEN_CENTRAL_MIRROR_URL`      | Mirror base URL, e.g. `https://repo.example.com/central`       |
| `username`          | `MAVEN_CENTRAL_MIRROR_USERNAME` | Mirror username                                                |
| `password`          | `MAVEN_CENTRAL_MIRROR_PASSWORD` | Mirror password or token                                       |

The defaults are the variables `maven-central-mirror` exports, so after it, only `distribution-urls` is needed.

The cache path is a hash of the exact URL, so copy `distributionUrl` as is. List one URL for each Takari wrapper the job runs, also for checkouts made later in the job, e.g. tags built by Antora:

```bash
# Takari jar?
unzip -l .mvn/wrapper/maven-wrapper.jar | grep -q META-INF/maven/io.takari/ && echo Takari

# URL to list, e.g. https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/3.9.0/apache-maven-3.9.0-bin.zip
sed -n 's/^distributionUrl=//p' .mvn/wrapper/maven-wrapper.properties
```

## `blackhole-maven-central`

Makes Maven Central unreachable for the rest of the job. Use it before the mirror action to prove builds don't bypass the mirror.

| Input   | Default                                  | Description                            |
|---------|------------------------------------------|----------------------------------------|
| `hosts` | `repo.maven.apache.org repo1.maven.org`  | Space-separated Maven Central hostnames |

It doesn't catch hardcoded IPs, or containers that have their own DNS.

## Usage

```yaml
jobs:
  build:
    runs-on: ubuntu-latest
    env:
      # Step conditions can't read secrets
      HAS_MAVEN_CENTRAL_MIRROR: ${{ secrets.MAVEN_CENTRAL_MIRROR_URL != '' }}
    steps:
      - uses: actions/checkout@v7
      - uses: actions/setup-java@v6
        with:
          distribution: 'temurin'
          java-version: '25'
          cache: 'maven' # or 'gradle'

      # Optional: proves the build doesn't bypass the mirror
      - name: Blackhole Maven Central
        if: ${{ env.HAS_MAVEN_CENTRAL_MIRROR == 'true' }}
        uses: mhalbritter/maven-central-proxying/.github/actions/blackhole-maven-central@main

      - name: Set up Maven Central mirror
        if: ${{ env.HAS_MAVEN_CENTRAL_MIRROR == 'true' }}
        uses: mhalbritter/maven-central-proxying/.github/actions/maven-central-mirror@main
        with:
          url: ${{ secrets.MAVEN_CENTRAL_MIRROR_URL }}
          username: ${{ secrets.MAVEN_CENTRAL_MIRROR_USERNAME }}
          password: ${{ secrets.MAVEN_CENTRAL_MIRROR_PASSWORD }}

      # Only for Takari wrappers
      - name: Seed Takari wrapper
        if: ${{ env.HAS_MAVEN_CENTRAL_MIRROR == 'true' }}
        uses: mhalbritter/maven-central-proxying/.github/actions/seed-takari-wrapper@main
        with:
          distribution-urls: |
            https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/3.9.0/apache-maven-3.9.0-bin.zip

      # Maven
      - run: ./mvnw --batch-mode verify
      # Gradle
      - run: ./gradlew build
```

## Running locally

Uses the same files as the action.

```bash
# Read by maven-central-mirror.settings.xml and the init script
export MAVEN_CENTRAL_MIRROR_URL=https://repo.example.com/central
export MAVEN_CENTRAL_MIRROR_USERNAME=me
export MAVEN_CENTRAL_MIRROR_PASSWORD=secret

base=https://raw.githubusercontent.com/mhalbritter/maven-central-proxying/main/.github/actions/maven-central-mirror
```

### Maven:

```bash
curl -fsSLO "$base/maven-central-mirror.settings.xml"
./mvnw --global-settings maven-central-mirror.settings.xml -Dmaven.repo.local=/tmp/mirror-test-m2 verify
```

Drop `-Dmaven.repo.local` to use your Maven cache.

### Gradle:

```bash
curl -fsSLO "$base/maven-central-mirror.init.gradle"
GRADLE_USER_HOME=/tmp/mirror-test-gradle ./gradlew -I maven-central-mirror.init.gradle build --info
```

Drop the `GRADLE_USER_HOME` variable to use your Gradle cache.

