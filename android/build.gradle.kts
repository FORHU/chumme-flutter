allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// mapbox_maps_flutter 2.31 skips 'kotlin-android' on AGP 9+, assuming AGP's
// built-in Kotlin, but gradle.properties turns that off
// (android.builtInKotlin=false), so its `kotlin {}` block has nothing to bind
// to. Apply the Kotlin plugin to that one module, right after its Android one.
subprojects {
    if (name == "mapbox_maps_flutter") {
        pluginManager.withPlugin("com.android.library") {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
