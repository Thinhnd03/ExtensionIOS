// The app's entry point (linker flag -e _ExtensionMainC, project.yml), before any Swift runs.
//
// With the IPA runtime inside the app (Frameworks/LiveContainerShared.framework, from zContainer: see
// tools/runtime/README.md), it hands over to zContainer's LiveContainerMain, as zContainer's own LiveContainerMainC
// does: when an app installed in Ứng dụng IPA was chosen to open full screen, this process becomes that app; else
// LiveContainerMain calls back ExtensionHostMain, which starts Extension's own UI (ExtensionApp, Swift's main).
// Without the runtime (simulator, tests, a build without it), Extension starts directly.

#include <dlfcn.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Swift's entry for `@main struct ExtensionApp`.
extern int main(int argc, char *argv[]);

static int ExtensionHostMain(int argc, char *argv[]) {
    return main(argc, argv);
}

int ExtensionMainC(int argc, char *argv[], char *envp[]) {
    const char *home = getenv("HOME");
    if (home) {
        // libraries a guest app needs loaded first (LCAppModel writes them before relaunching), as LiveContainerMainC
        char path[PATH_MAX];
        snprintf(path, sizeof(path), "%s/Library/preloadLibraries.txt", home);
        FILE *file = fopen(path, "r");
        if (file) {
            char line[PATH_MAX];
            while (fgets(line, sizeof(line), file)) {
                size_t len = strlen(line);
                if (len > 0 && line[len - 1] == '\n') line[len - 1] = '\0';
                dlopen(line, RTLD_LAZY | RTLD_GLOBAL);
            }
            fclose(file);
            remove(path);
        }
    }

    void *shared = dlopen("@executable_path/Frameworks/LiveContainerShared.framework/LiveContainerShared", RTLD_LAZY | RTLD_GLOBAL);
    if (!shared) {
        return main(argc, argv);
    }
    void (*setHostUIMain)(int (*)(int, char *[])) = (void (*)(int (*)(int, char *[])))dlsym(shared, "LCSetHostUIMain");
    int (*liveContainerMain)(int, char *[], char *[]) = (int (*)(int, char *[], char *[]))dlsym(shared, "LiveContainerMain");
    if (!setHostUIMain || !liveContainerMain) {
        return main(argc, argv);
    }
    setHostUIMain(ExtensionHostMain);
    return liveContainerMain(argc, argv, envp);
}
