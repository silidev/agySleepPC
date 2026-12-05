Set-StrictMode -Version Latest

if (-not ('AgySleepNative' -as [type])) {
    Add-Type -Language CSharp @"
using System;
using System.Runtime.InteropServices;

public static class AgySleepNative {
    [StructLayout(LayoutKind.Sequential)]
    private struct LASTINPUTINFO {
        public uint cbSize;
        public uint dwTime;
    }

    [DllImport("user32.dll")]
    private static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);

    [DllImport("powrprof.dll", SetLastError = true)]
    private static extern bool SetSuspendState(bool hibernate, bool forceCritical, bool disableWakeEvent);

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    private class MMDeviceEnumeratorComObject {}

    [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDeviceEnumerator {
        int EnumAudioEndpoints(int dataFlow, int dwStateMask, out IntPtr ppDevices);
        int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppEndpoint);
    }

    [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDevice {
        int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface);
    }

    [Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioMeterInformation {
        int GetPeakValue(out float pfPeak);
    }

    public static long GetIdleMilliseconds() {
        LASTINPUTINFO lii = new LASTINPUTINFO();
        lii.cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO));
        if (!GetLastInputInfo(ref lii)) return -1;
        uint tick = (uint)Environment.TickCount;
        return (long)(unchecked(tick - lii.dwTime));
    }

    public static float GetMasterAudioPeak() {
        try {
            var enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumeratorComObject());
            IMMDevice device;
            int hr = enumerator.GetDefaultAudioEndpoint(0, 1, out device); // eRender=0, eMultimedia=1
            if (hr != 0 || device == null) return 0f;
            Guid iid = typeof(IAudioMeterInformation).GUID;
            object obj;
            hr = device.Activate(ref iid, 23, IntPtr.Zero, out obj); // CLSCTX_ALL=23
            if (hr != 0 || obj == null) return 0f;
            var meter = (IAudioMeterInformation)obj;
            float peak;
            hr = meter.GetPeakValue(out peak);
            return hr == 0 ? peak : 0f;
        } catch {
            return 0f;
        }
    }

    public static bool SuspendSystem() {
        return SetSuspendState(false, false, false);
    }
}
"@
}

function Get-UserIdleMinutes {
    <#
    .SYNOPSIS
    Returns minutes since the last mouse or keyboard input on the interactive desktop.
    #>
    $ms = [AgySleepNative]::GetIdleMilliseconds()
    if ($ms -lt 0) { return 0.0 }
    return [math]::Round($ms / 60000.0, 2)
}

function Get-MasterAudioPeak {
    <#
    .SYNOPSIS
    Returns the current Core Audio master render peak (0.0 to 1.0).
    #>
    return [double][AgySleepNative]::GetMasterAudioPeak()
}

function Invoke-SystemStandby {
    <#
    .SYNOPSIS
    Puts the Windows machine into S3 standby with wake events enabled.
    #>
    return [bool][AgySleepNative]::SuspendSystem()
}

Export-ModuleMember -Function Get-UserIdleMinutes, Get-MasterAudioPeak, Invoke-SystemStandby
