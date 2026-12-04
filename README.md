# Maven Central Mirror

GitHub Actions to route Maven and Gradle builds through a Maven Central mirror.

## `maven-central-mirror`

Makes all later Maven and Gradle builds in the job download Maven Central artifacts from a mirror.

```
Maven  ──► MAVEN_ARGS / MAVEN_CONFIG --global-settings maven-central-mirror.settings.xml ──┐
mvnw   ──► MVNW_REPOURL (Maven distribution) ─────────────────────────────────────────────────┼──► mirror ──► Maven Central
Gradle ──► ~/.gradle/init.d/maven-central-mirror.init.gradle ────────────────────────────────┘
             └─► plugin-portal-url (optional) ──► Gradle Plugin Portal
```

| Input                    | Default    | Description                                              |
|--------------------------|------------|----------------------------------------------------------|
| `url`                    | required   | Mirror base URL, e.g. `https://repo.example.com/central` |
| `username`               | required   | Mirror username                                          |
| `password`               | required   | Mirror password or token                                 |
| `plugin-portal-url`      | none, uses the portal directly | Gradle Plugin Portal mirror URL, e.g. `https://repo.example.com/gradle-plugins` |
| `plugin-portal-username` | `username` | Plugin Portal mirror username                            |
| `plugin-portal-password` | `password` | Plugin Portal mirror password or token                   |

The portal credentials default to the mirror's only if `plugin-portal-url` has the same scheme, host and port as `url`. Otherwise the portal mirror is used anonymously, so the mirror token never reaches another server.

### Maven Wrapper

Use an [Apache Maven Wrapper](https://maven.apache.org/tools/wrapper/) 3.2.0 or newer. Takari's `io.takari:maven-wrapper` can't download Maven from the mirror. Upgrade to the Apache Maven Wrapper. If that's not possible, use [`seed-takari-wrapper`](#seed-takari-wrapper).

Check the version in the `mvnw` header:

```
# Apache Maven Wrapper startup batch script, version 3.3.4   ← supported
# Maven2 Start Up Batch script                               ← Takari
```

Update the wrapper, keeping the Maven version from `.mvn/wrapper/maven-wrapper.properties`:

```bash
./mvnw -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper
```

## `blackhole-maven-central`

Makes Maven Central unreachable for the rest of the job. Use it before the mirror action to prove builds don't bypass the mirror.

| Input   | Default                                  | Description                            |
|---------|------------------------------------------|----------------------------------------|
| `hosts` | `repo.maven.apache.org repo1.maven.org`  | Space-separated Maven Central hostnames |

It doesn't catch hardcoded IPs, or containers that have their own DNS.

## Usage example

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
        uses: spring-io/maven-central-mirror-action/.github/actions/blackhole-maven-central@49515bbafbcf7a8737aac47f7c9afa53106379a6 # v0.0.1

      - name: Set up Maven Central mirror
        if: ${{ env.HAS_MAVEN_CENTRAL_MIRROR == 'true' }}
        uses: spring-io/maven-central-mirror-action/.github/actions/maven-central-mirror@49515bbafbcf7a8737aac47f7c9afa53106379a6 # v0.0.1
        with:
          url: ${{ secrets.MAVEN_CENTRAL_MIRROR_URL }}
          username: ${{ secrets.MAVEN_CENTRAL_MIRROR_USERNAME }}
          password: ${{ secrets.MAVEN_CENTRAL_MIRROR_PASSWORD }}

      # Only for Takari wrappers which you can't update (e.g. in tags built through Antora)
      - name: Seed Takari wrapper
        if: ${{ env.HAS_MAVEN_CENTRAL_MIRROR == 'true' }}
        uses: spring-io/maven-central-mirror-action/.github/actions/seed-takari-wrapper@49515bbafbcf7a8737aac47f7c9afa53106379a6 # v0.0.1
        with:
          distribution-urls: |
            https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/3.9.0/apache-maven-3.9.0-bin.zip

      # Maven
      - run: ./mvnw --batch-mode verify
      # Gradle
      - run: ./gradlew build
```

## `seed-takari-wrapper`

Only needed for the old Takari wrapper. Prefer [updating to the Apache Maven Wrapper](#maven-wrapper).

Downloads the Maven distributions from the mirror, so Takari wrappers don't download them from Central. Run it after `maven-central-mirror`:

```yaml
- name: Seed Takari wrapper
  uses: spring-io/maven-central-mirror-action/.github/actions/seed-takari-wrapper@49515bbafbcf7a8737aac47f7c9afa53106379a6 # v0.0.1
  with:
    distribution-urls: |
      https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/3.9.0/apache-maven-3.9.0-bin.zip
```

| Input               | Default                         | Description                                                    |
|---------------------|---------------------------------|----------------------------------------------------------------|
| `distribution-urls` | required                        | `distributionUrl` values from `.mvn/wrapper/maven-wrapper.properties`, one per line, copied as is |
| `url`               | `MAVEN_CENTRAL_MIRROR_URL`      | Mirror base URL, e.g. `https://repo.example.com/central`       |
| `username`          | `MAVEN_CENTRAL_MIRROR_USERNAME` | Mirror username                                                |
| `password`          | `MAVEN_CENTRAL_MIRROR_PASSWORD` | Mirror password or token                                       |

List a URL for every Takari wrapper the job runs, including later checkouts, e.g. tags built by Antora.

## Running locally

Uses the same files as the action.

```bash
# Read by maven-central-mirror.settings.xml and the init script
export MAVEN_CENTRAL_MIRROR_URL=https://repo.example.com/central
export MAVEN_CENTRAL_MIRROR_USERNAME=me
export MAVEN_CENTRAL_MIRROR_PASSWORD=secret
# Optional, Gradle only
export MAVEN_CENTRAL_MIRROR_PORTAL_URL=https://repo.example.com/gradle-plugins
# Optional, default to the ones above on the same scheme, host and port, else none
export MAVEN_CENTRAL_MIRROR_PORTAL_USERNAME=me
export MAVEN_CENTRAL_MIRROR_PORTAL_PASSWORD=secret

base=https://raw.githubusercontent.com/spring-io/maven-central-mirror-action/v0.0.1/.github/actions/maven-central-mirror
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

## License

Open Source software released under the [Apache 2.0 license](https://www.apache.org/licenses/LICENSE-2.0.html).
