pluginManagement {
    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "LucidaAlbum"

include(":app")
include(":core:domain")
include(":core:rendering")
include(":core:data")
include(":core:designsystem")
include(":feature:eraser")
include(":feature:livetovideo")
include(":feature:lutstudio")
