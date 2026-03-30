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

fun Project.ensureNamespaceForLegacyAndroidPlugin() {
    // AGP 8+ requires namespace in every Android module.
    // Some older Flutter plugins in pub cache still omit it.
    val androidExt = extensions.findByName("android") ?: return

    try {
        val getNamespace = androidExt.javaClass.methods.firstOrNull {
            it.name == "getNamespace" && it.parameterCount == 0
        } ?: return
        val setNamespace = androidExt.javaClass.methods.firstOrNull {
            it.name == "setNamespace" && it.parameterCount == 1
        } ?: return

        val currentNamespace = getNamespace.invoke(androidExt) as? String
        if (!currentNamespace.isNullOrBlank()) {
            return
        }

        val manifest = file("src/main/AndroidManifest.xml")
        val manifestNamespace = if (manifest.exists()) {
            val text = manifest.readText()
            Regex("package\\s*=\\s*\"([^\"]+)\"")
                .find(text)
                ?.groupValues
                ?.getOrNull(1)
        } else {
            null
        }

        val fallbackNamespace = "dev.active.${name.replace('-', '_')}"
        setNamespace.invoke(androidExt, manifestNamespace ?: fallbackNamespace)
    } catch (_: Exception) {
        // Best-effort workaround for legacy plugin modules.
    }
}

subprojects {
    if (state.executed) {
        ensureNamespaceForLegacyAndroidPlugin()
    } else {
        afterEvaluate {
            ensureNamespaceForLegacyAndroidPlugin()
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
