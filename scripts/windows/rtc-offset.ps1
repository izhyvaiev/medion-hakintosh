# Prints the boot argument for the hardware clock, from the firmware variable RTCInfo. Read only, as administrator.
Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class FwVar {
 [StructLayout(LayoutKind.Sequential,Pack=4)] struct TP { public int n; public long luid; public int attr; }
 [DllImport("advapi32.dll",SetLastError=true)] static extern bool OpenProcessToken(IntPtr h,int a,out IntPtr t);
 [DllImport("advapi32.dll",SetLastError=true,CharSet=CharSet.Unicode)] static extern bool LookupPrivilegeValue(string s,string n,out long l);
 [DllImport("advapi32.dll",SetLastError=true)] static extern bool AdjustTokenPrivileges(IntPtr t,bool d,ref TP n,int l,IntPtr p,IntPtr r);
 [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
 [DllImport("kernel32.dll",SetLastError=true,CharSet=CharSet.Unicode)] static extern int GetFirmwareEnvironmentVariable(string n,string g,byte[] b,int s);
 public static byte[] Read(string n,string g){ IntPtr t; OpenProcessToken(GetCurrentProcess(),0x28,out t); TP p=new TP(); p.n=1; p.attr=2; LookupPrivilegeValue(null,"SeSystemEnvironmentPrivilege",out p.luid); AdjustTokenPrivileges(t,false,ref p,0,IntPtr.Zero,IntPtr.Zero);
  byte[] b=new byte[4096]; int r=GetFirmwareEnvironmentVariable(n,g,b,b.Length); byte[] o=new byte[r]; Array.Copy(b,o,r); return o; } }
"@
$b=[FwVar]::Read('RTCInfo','{882F8C2B-9646-435F-8DE5-F208FF80C1BD}'); if ($b.Length -lt 4) { 'RTCInfo not found (administrator?)'; return }
"x1e-rtc-offset=$([BitConverter]::ToUInt32($b,0) + 315964800)"      # seconds since the GPS epoch (1980) -> Unix time
