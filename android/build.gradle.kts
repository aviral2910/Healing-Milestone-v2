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
    val addCheckerQual = {
        if (configurations.findByName("compileOnly") != null) {
            dependencies.add("compileOnly", "org.checkerframework:checker-qual:3.49.3")
        }
    }
    if (project.state.executed) {
        addCheckerQual()
    } else {
        afterEvaluate { addCheckerQual() }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
