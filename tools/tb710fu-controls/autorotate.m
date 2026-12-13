#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/message.h>
#include <dlfcn.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <notify.h>

static const char *kDirPath = "/Users/Shared/tb710fu_controls";
static const char *kRotPath = "/Users/Shared/tb710fu_controls/autorotate";
static const char *kAlsPath = "/Users/Shared/tb710fu_controls/autobrightness";
static const char *kAlsReqPath = "/Users/Shared/tb710fu_controls/autobrightness.req";
static const char *kNotifyName = "com.tb710fu.controls.changed";

typedef int (*DSIsEnabledFunc)(uint32_t, bool *);
typedef int (*DSEnableFunc)(uint32_t, bool);

static DSIsEnabledFunc gDSGetALS = NULL;
static DSEnableFunc gDSSetALS = NULL;

static void initDisplayServices(void) {
    void *ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW);
    if (ds) {
        gDSGetALS = (DSIsEnabledFunc)dlsym(ds, "DisplayServicesAmbientLightCompensationEnabled");
        gDSSetALS = (DSEnableFunc)dlsym(ds, "DisplayServicesEnableAmbientLightCompensation");
    }
}

static int readFlag(const char *path, int defVal) {
    FILE *f = fopen(path, "r");
    if (!f) return defVal;
    int v = defVal;
    (void)fscanf(f, "%d", &v);
    fclose(f);
    return v != 0 ? 1 : 0;
}

static void writeFlag(const char *path, int val) {
    FILE *f = fopen(path, "w");
    if (!f) return;
    fprintf(f, "%d\n", val ? 1 : 0);
    fclose(f);
    chmod(path, 0666);
}

static void syncAutoBrightness(void) {
    if (!gDSGetALS || !gDSSetALS) return;
    // Apply pending request from Control Center widget if present
    FILE *rf = fopen(kAlsReqPath, "r");
    if (rf) {
        int req = 1;
        if (fscanf(rf, "%d", &req) == 1) {
            gDSSetALS(1, req != 0);
            NSLog(@"tb710fu-autorotate: set AutoBrightness -> %d", req != 0);
        }
        fclose(rf);
        unlink(kAlsReqPath);
    }
    bool en = false;
    if (gDSGetALS(1, &en) == 0) {
        int cur = readFlag(kAlsPath, -1);
        if (cur != (en ? 1 : 0)) {
            writeFlag(kAlsPath, en ? 1 : 0);
        }
    }
}

static int readSensorOrientation(void) {
    int deg = -1;
    size_t sz = sizeof(deg);
    if (sysctlbyname("kern.tb710fu_orientation", &deg, &sz, NULL, 0) != 0)
        return -1;
    return deg;
}

// TB710FU IMU: normal upright landscape (macOS 0 deg) has +X down -> sensor orient=90.
static int mapSensorToDisplayRotation(int sensorDeg) {
    switch (sensorDeg) {
        case 90:  return 0;
        case 0:   return 90;
        case 270: return 180;
        case 180: return 270;
        default:  return -1;
    }
}

static void applyDisplayRotation(int targetDeg) {
    uint32_t did = CGMainDisplayID();
    int curDeg = (int)llround(CGDisplayRotation(did));
    if (curDeg == targetDeg) return;

    static id mpMgr = nil;
    if (!mpMgr) {
        NSBundle *mp = [NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/MonitorPanel.framework"];
        [mp load];
        Class mgrCls = NSClassFromString(@"MPDisplayMgr");
        if (mgrCls) mpMgr = [[mgrCls alloc] init];
    }
    if (!mpMgr) return;
    NSArray *displays = [mpMgr performSelector:@selector(displays)];
    id d = displays.firstObject;
    if (!d) return;
    ((void (*)(id, SEL, int))objc_msgSend)(d, @selector(setOrientation:), targetDeg);
    NSLog(@"tb710fu-autorotate: rotated display %d -> %d", curDeg, targetDeg);
}

int main(void) {
    @autoreleasepool {
        mkdir(kDirPath, 0777);
        chmod(kDirPath, 0777);
        initDisplayServices();
        syncAutoBrightness();

        int lastCandidate = -1;
        int stableCount = 0;
        int notifyToken = 0;
        notify_register_check(kNotifyName, &notifyToken);
        NSLog(@"tb710fu-autorotate: started (rot=%d als=%d)",
              readFlag(kRotPath, 0), readFlag(kAlsPath, 1));
        for (;;) {
            @autoreleasepool {
                syncAutoBrightness();
                if (!readFlag(kRotPath, 0)) {
                    lastCandidate = -1;
                    stableCount = 0;
                    usleep(250000);
                    continue;
                }
                int sdeg = readSensorOrientation();
                int target = mapSensorToDisplayRotation(sdeg);
                if (target >= 0) {
                    if (target == lastCandidate) {
                        stableCount++;
                        if (stableCount == 2) {
                            applyDisplayRotation(target);
                        }
                    } else {
                        lastCandidate = target;
                        stableCount = 1;
                    }
                }
                usleep(250000);
            }
        }
    }
    return 0;
}
