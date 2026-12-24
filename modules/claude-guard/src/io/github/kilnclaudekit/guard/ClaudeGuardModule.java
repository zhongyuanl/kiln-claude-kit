package io.github.kilnclaudekit.guard;

import java.io.File;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Set;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage.LoadPackageParam;

/**
 * Minimal, transparent Xposed/Vector module for Kiln-Claude-Kit.
 *
 * Strictly scoped to com.anthropic.claude. Zero network access, zero telemetry,
 * zero obfuscation. Filters common root / QEMU / Kiln device-node existence checks
 * so client-side probes see a normal stock phone environment.
 */
public final class ClaudeGuardModule implements IXposedHookLoadPackage {

    private static final String TARGET_PKG = "com.anthropic.claude";

    private static final Set<String> HIDDEN_EXACT = new HashSet<>(Arrays.asList(
            "/system/bin/su",
            "/system/xbin/su",
            "/sbin/su",
            "/su/bin/su",
            "/system/app/Superuser.apk",
            "/system/bin/.ext/.su",
            "/data/adb",
            "/data/adb/ksu",
            "/data/adb/modules",
            "/data/adb/magisk",
            "/dev/qemu_pipe",
            "/dev/goldfish_pipe",
            "/dev/socket/qemud",
            "/system/lib/libc_malloc_debug_qemu.so",
            "/system/bin/qemu-props",
            "/sys/qemu_trace"
    ));

    private static final String[] HIDDEN_PREFIXES = new String[] {
            "/data/adb/",
            "/dev/virtio-ports/kiln.",
            "/dev/vport",
            "/proc/sys/kernel/ksu"
    };

    private static boolean shouldHide(Object fileObj) {
        if (!(fileObj instanceof File)) {
            return false;
        }
        String path = ((File) fileObj).getPath();
        if (path == null || path.isEmpty()) {
            return false;
        }
        if (HIDDEN_EXACT.contains(path)) {
            return true;
        }
        for (String prefix : HIDDEN_PREFIXES) {
            if (path.startsWith(prefix)) {
                return true;
            }
        }
        return false;
    }

    @Override
    public void handleLoadPackage(LoadPackageParam lpparam) {
        if (!TARGET_PKG.equals(lpparam.packageName)) {
            return;
        }
        XC_MethodHook returnFalseIfHidden = new XC_MethodHook() {
            @Override
            protected void beforeHookedMethod(MethodHookParam param) {
                if (shouldHide(param.thisObject)) {
                    param.setResult(Boolean.FALSE);
                }
            }
        };
        XposedHelpers.findAndHookMethod(File.class, "exists", returnFalseIfHidden);
        XposedHelpers.findAndHookMethod(File.class, "canRead", returnFalseIfHidden);
        XposedHelpers.findAndHookMethod(File.class, "canExecute", returnFalseIfHidden);
        XposedHelpers.findAndHookMethod(File.class, "isFile", returnFalseIfHidden);
        XposedHelpers.findAndHookMethod(File.class, "isDirectory", returnFalseIfHidden);
        XposedHelpers.findAndHookMethod(File.class, "list", new XC_MethodHook() {
            @Override
            protected void beforeHookedMethod(MethodHookParam param) {
                if (shouldHide(param.thisObject)) {
                    param.setResult(null);
                }
            }
        });
        XposedHelpers.findAndHookMethod(File.class, "listFiles", new XC_MethodHook() {
            @Override
            protected void beforeHookedMethod(MethodHookParam param) {
                if (shouldHide(param.thisObject)) {
                    param.setResult(null);
                }
            }
        });
    }
}
