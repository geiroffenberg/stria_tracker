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
    // Fix: AGP 8.0+ requires namespace; some plugins don't declare one.
    // Also compile old plugins against the same SDK as the app: AGP 9 rejects
    // plugins compiled against an API older than their dependencies need.
    // Register before evaluationDependsOn triggers evaluation below.
    project.afterEvaluate {
        extensions.findByType(com.android.build.gradle.BaseExtension::class.java)?.run {
            if (namespace == null) namespace = group.toString()
            val api = compileSdkVersion?.removePrefix("android-")?.toIntOrNull() ?: 0
            if (api in 1..35) compileSdkVersion(36)
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
