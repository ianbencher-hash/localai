# LocalAI ProcessBroker private native ProcessFactory.
# Dot-source only inside ProcessBrokerHost.ps1. HGC never loads this file.
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if(-not ('LocalAI.ProcessBroker.ProcessBrokerNative' -as [type])){
$source=@'
using System;
using System.IO;
using System.Collections.Generic;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Security.Cryptography;
using System.ComponentModel;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Win32.SafeHandles;

namespace LocalAI.ProcessBroker {
    public sealed class BrokerPeerIdentity {
        public int ProcessId { get; set; }
        public long ProcessCreationFileTimeUtc { get; set; }
        public string OwnerSid { get; set; }
        public int SessionId { get; set; }
        public string ExecutablePath { get; set; }
        public string ExecutableSha256 { get; set; }
    }

    public sealed class BrokerCaptureResult {
        public string Path { get; set; }
        public long Bytes { get; set; }
        public string Sha256 { get; set; }
        public bool Durable { get; set; }
    }

    public sealed class BrokerStartedProcess : IDisposable {
        public SafeFileHandle ProcessHandle { get; internal set; }
        public SafeFileHandle PrimaryThreadHandle { get; internal set; }
        public SafeFileHandle JobHandle { get; internal set; }
        public SafeFileHandle StdoutReadHandle { get; internal set; }
        public SafeFileHandle StderrReadHandle { get; internal set; }
        public int ProcessId { get; internal set; }
        public long ProcessCreationFileTimeUtc { get; internal set; }
        public string JobIdentity { get; internal set; }
        public uint JobLimitFlags { get; internal set; }
        public string EnvironmentIdentitySha256 { get; internal set; }
        public bool IsInJob { get; internal set; }
        public Task<BrokerCaptureResult> StdoutCapture { get; internal set; }
        public Task<BrokerCaptureResult> StderrCapture { get; internal set; }
        public void Dispose() {
            Close(ProcessHandle); Close(PrimaryThreadHandle); Close(JobHandle);
            Close(StdoutReadHandle); Close(StderrReadHandle);
        }
        private static void Close(SafeFileHandle h) { if(h!=null) try { h.Dispose(); } catch {} }
    }

    public static class ProcessBrokerNative {
        private const uint PIPE_ACCESS_DUPLEX=0x00000003;
        private const uint PIPE_TYPE_BYTE=0x00000000, PIPE_READMODE_BYTE=0x00000000, PIPE_WAIT=0x00000000, PIPE_REJECT_REMOTE_CLIENTS=0x00000008;
        private const uint PROCESS_QUERY_LIMITED_INFORMATION=0x1000, PROCESS_DUP_HANDLE=0x0040;
        private const uint SYNCHRONIZE=0x00100000;
        private const uint STARTF_USESTDHANDLES=0x00000100;
        private const uint EXTENDED_STARTUPINFO_PRESENT=0x00080000, CREATE_SUSPENDED=0x00000004, CREATE_UNICODE_ENVIRONMENT=0x00000400;
        private const int PROC_THREAD_ATTRIBUTE_JOB_LIST=0x0002000D, PROC_THREAD_ATTRIBUTE_HANDLE_LIST=0x00020002;
        private const uint HANDLE_FLAG_INHERIT=0x00000001;
        private const uint JOB_OBJECT_LIMIT_BREAKAWAY_OK=0x00000800, JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK=0x00001000, JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE=0x00002000;
        private const int JobObjectExtendedLimitInformation=9, JobObjectBasicAccountingInformation=1;
        private const uint DUPLICATE_SAME_ACCESS=0x00000002;
        private const uint TOKEN_QUERY=0x0008;
        private const int TokenUser=1;
        private const uint GENERIC_READ=0x80000000, FILE_SHARE_READ=1, FILE_SHARE_WRITE=2, OPEN_EXISTING=3, FILE_ATTRIBUTE_NORMAL=0x80;
        private const uint ERROR_PIPE_CONNECTED=535;
        private const uint WAIT_OBJECT_0=0, WAIT_TIMEOUT=258, INFINITE=0xffffffff;

        [StructLayout(LayoutKind.Sequential)] private struct SECURITY_ATTRIBUTES { public int nLength; public IntPtr lpSecurityDescriptor; public int bInheritHandle; }
        [StructLayout(LayoutKind.Sequential)] private struct FILETIME { public uint Low; public uint High; public long Value { get { return ((long)High<<32)|Low; } } }
        [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] private struct STARTUPINFO {
            public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
            public uint dwX,dwY,dwXSize,dwYSize,dwXCountChars,dwYCountChars,dwFillAttribute,dwFlags;
            public short wShowWindow,cbReserved2; public IntPtr lpReserved2;
            public IntPtr hStdInput,hStdOutput,hStdError;
        }
        [StructLayout(LayoutKind.Sequential)] private struct STARTUPINFOEX { public STARTUPINFO StartupInfo; public IntPtr lpAttributeList; }
        [StructLayout(LayoutKind.Sequential)] private struct PROCESS_INFORMATION { public IntPtr hProcess,hThread; public uint dwProcessId,dwThreadId; }
        [StructLayout(LayoutKind.Sequential)] private struct JOBOBJECT_BASIC_LIMIT_INFORMATION {
            public long PerProcessUserTimeLimit,PerJobUserTimeLimit;
            public uint LimitFlags;
            public UIntPtr MinimumWorkingSetSize,MaximumWorkingSetSize;
            public uint ActiveProcessLimit;
            public UIntPtr Affinity;
            public uint PriorityClass,SchedulingClass;
        }
        [StructLayout(LayoutKind.Sequential)] private struct IO_COUNTERS { public ulong ReadOperationCount,WriteOperationCount,OtherOperationCount,ReadTransferCount,WriteTransferCount,OtherTransferCount; }
        [StructLayout(LayoutKind.Sequential)] private struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION {
            public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
            public IO_COUNTERS IoInfo;
            public UIntPtr ProcessMemoryLimit,JobMemoryLimit,PeakProcessMemoryUsed,PeakJobMemoryUsed;
        }
        [StructLayout(LayoutKind.Sequential)] private struct JOBOBJECT_BASIC_ACCOUNTING_INFORMATION {
            public long TotalUserTime,TotalKernelTime,ThisPeriodTotalUserTime,ThisPeriodTotalKernelTime;
            public uint TotalPageFaultCount,TotalProcesses,ActiveProcesses,TotalTerminatedProcesses;
        }
        [StructLayout(LayoutKind.Sequential)] private struct TOKEN_USER { public IntPtr UserSid; public uint Attributes; }

        [DllImport("kernel32.dll",SetLastError=true,CharSet=CharSet.Unicode)] private static extern SafePipeHandle CreateNamedPipeW(string name,uint openMode,uint pipeMode,uint maxInstances,uint outBuffer,uint inBuffer,uint timeout,ref SECURITY_ATTRIBUTES sa);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool ConnectNamedPipe(SafePipeHandle pipe,IntPtr overlapped);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetNamedPipeClientProcessId(SafePipeHandle pipe,out uint pid);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetNamedPipeServerProcessId(SafePipeHandle pipe,out uint pid);
        [DllImport("advapi32.dll",SetLastError=true,CharSet=CharSet.Unicode)] private static extern bool ConvertStringSecurityDescriptorToSecurityDescriptorW(string sddl,uint revision,out IntPtr sd,out uint size);
        [DllImport("kernel32.dll")] private static extern IntPtr LocalFree(IntPtr mem);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool SetHandleInformation(SafeFileHandle handle,uint mask,uint flags);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool CreatePipe(out SafeFileHandle read,out SafeFileHandle write,ref SECURITY_ATTRIBUTES sa,uint size);
        [DllImport("kernel32.dll",SetLastError=true,CharSet=CharSet.Unicode)] private static extern SafeFileHandle CreateFileW(string name,uint access,uint share,ref SECURITY_ATTRIBUTES sa,uint creation,uint flags,IntPtr template);
        [DllImport("kernel32.dll",SetLastError=true,CharSet=CharSet.Unicode)] private static extern SafeFileHandle CreateJobObjectW(IntPtr sa,string name);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool SetInformationJobObject(SafeFileHandle job,int infoClass,IntPtr info,uint length);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool QueryInformationJobObject(SafeFileHandle job,int infoClass,IntPtr info,uint length,out uint returned);
        [DllImport("kernel32.dll",SetLastError=true,CharSet=CharSet.Unicode)] private static extern bool InitializeProcThreadAttributeList(IntPtr list,int count,uint flags,ref IntPtr size);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool UpdateProcThreadAttribute(IntPtr list,uint flags,IntPtr attribute,IntPtr value,IntPtr size,IntPtr previous,IntPtr returnSize);
        [DllImport("kernel32.dll")] private static extern void DeleteProcThreadAttributeList(IntPtr list);
        [DllImport("kernel32.dll",SetLastError=true,CharSet=CharSet.Unicode)] private static extern bool CreateProcessW(string app, StringBuilder command, IntPtr procAttrs,IntPtr threadAttrs,bool inherit,uint flags,IntPtr env,string cwd,ref STARTUPINFOEX startup,out PROCESS_INFORMATION pi);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool IsProcessInJob(SafeFileHandle process,SafeFileHandle job,out bool result);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern uint ResumeThread(SafeFileHandle thread);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool TerminateJobObject(SafeFileHandle job,uint code);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool TerminateProcess(SafeFileHandle process,uint code);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern uint WaitForSingleObject(SafeFileHandle handle,uint milliseconds);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetExitCodeProcess(SafeFileHandle process,out uint code);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool GetProcessTimes(SafeFileHandle process,out FILETIME creation,out FILETIME exit,out FILETIME kernel,out FILETIME user);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern uint GetProcessId(SafeFileHandle process);
        [DllImport("kernel32.dll",SetLastError=true,CharSet=CharSet.Unicode)] private static extern bool QueryFullProcessImageNameW(SafeFileHandle process,uint flags,StringBuilder path,ref uint size);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool ProcessIdToSessionId(uint pid,out uint session);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern SafeFileHandle OpenProcess(uint access,bool inherit,uint pid);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool OpenProcessToken(SafeFileHandle process,uint access,out SafeFileHandle token);
        [DllImport("advapi32.dll",SetLastError=true)] private static extern bool GetTokenInformation(SafeFileHandle token,int infoClass,IntPtr info,int length,out int needed);
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool DuplicateHandle(IntPtr sourceProcess,SafeFileHandle sourceHandle,IntPtr targetProcess,out IntPtr targetHandle,uint desiredAccess,bool inherit,uint options);
        [DllImport("kernel32.dll")] private static extern IntPtr GetCurrentProcess();
        [DllImport("kernel32.dll",SetLastError=true)] private static extern bool CloseHandle(IntPtr handle);

        // The path is substituted by the PowerShell loader only for this explicit
        // CI TestHarness process. Production never loads or calls this DLL.
        private const string BoundaryShimPath = "__BOUNDARY_SHIM_PATH__";
        [UnmanagedFunctionPointer(CallingConvention.StdCall,CharSet=CharSet.Unicode)]
        private delegate void NativeBoundaryCallback([MarshalAs(UnmanagedType.LPWStr)] string marker);
        [DllImport(BoundaryShimPath,EntryPoint="LocalAI_CreateProcessW",SetLastError=true,CharSet=CharSet.Unicode,CallingConvention=CallingConvention.StdCall)]
        private static extern bool BoundaryShimCreateProcessW(string app,StringBuilder command,IntPtr procAttrs,IntPtr threadAttrs,bool inherit,uint flags,IntPtr env,string cwd,ref STARTUPINFOEX startup,out PROCESS_INFORMATION pi,NativeBoundaryCallback callback);
        [DllImport(BoundaryShimPath,EntryPoint="LocalAI_ResumeThread",SetLastError=true,CallingConvention=CallingConvention.StdCall)]
        private static extern uint BoundaryShimResumeThread(SafeFileHandle thread,NativeBoundaryCallback callback);

        private static bool IsCiBoundaryShimActive() {
            string explicitSwitch=Environment.GetEnvironmentVariable("LOCALAI_P6B_TESTHARNESS_SWITCH");
            string harnessFlag=Environment.GetEnvironmentVariable("LOCALAI_P6B_TEST_HARNESS");
            if(!String.Equals(explicitSwitch,"1",StringComparison.Ordinal) &&
               !String.Equals(harnessFlag,"1",StringComparison.Ordinal)) return false;
            if(!String.Equals(explicitSwitch,"1",StringComparison.Ordinal) ||
               !String.Equals(harnessFlag,"1",StringComparison.Ordinal))
                throw new InvalidOperationException("P6B native boundary shim requires -TestHarness and LOCALAI_P6B_TEST_HARNESS=1 together.");
            string runner=Environment.GetEnvironmentVariable("RUNNER_TEMP");
            string caseRoot=Environment.GetEnvironmentVariable("LOCALAI_P6B_CASE_ROOT");
            string configured=Environment.GetEnvironmentVariable("LOCALAI_P6B_NATIVE_BOUNDARY_SHIM_PATH");
            if(!String.Equals(Environment.GetEnvironmentVariable("GITHUB_ACTIONS"),"true",StringComparison.Ordinal) ||
               String.IsNullOrWhiteSpace(runner) || String.IsNullOrWhiteSpace(caseRoot) || String.IsNullOrWhiteSpace(configured))
                throw new InvalidOperationException("P6B native boundary shim activation requires GitHub Actions, the explicit harness flag, case root and shim path.");
            string full=Path.GetFullPath(configured);
            string expected=Path.GetFullPath(BoundaryShimPath);
            string runnerFull=Path.GetFullPath(runner).TrimEnd(Path.DirectorySeparatorChar,Path.AltDirectorySeparatorChar)+Path.DirectorySeparatorChar;
            string caseFull=Path.GetFullPath(caseRoot).TrimEnd(Path.DirectorySeparatorChar,Path.AltDirectorySeparatorChar)+Path.DirectorySeparatorChar;
            if(!String.Equals(full,expected,StringComparison.OrdinalIgnoreCase) ||
               !full.StartsWith(runnerFull,StringComparison.OrdinalIgnoreCase) ||
               !full.StartsWith(caseFull,StringComparison.OrdinalIgnoreCase) || !File.Exists(full))
                throw new InvalidOperationException("P6B native boundary shim path is not the explicit compiled file beneath this RUNNER_TEMP case directory.");
            return true;
        }

        private static Exception LastError(string message) { return new Win32Exception(Marshal.GetLastWin32Error(),message); }
        public static SafePipeHandle CreateAndConnectServerPipe(string ownerSid) {
            IntPtr sd=IntPtr.Zero;
            try {
                string sddl="D:P(A;;GA;;;"+ownerSid+")(A;;GA;;;SY)";
                uint sdSize;
                if(!ConvertStringSecurityDescriptorToSecurityDescriptorW(sddl,1,out sd,out sdSize)) throw LastError("Create Broker pipe security descriptor failed.");
                SECURITY_ATTRIBUTES sa=new SECURITY_ATTRIBUTES(); sa.nLength=Marshal.SizeOf(typeof(SECURITY_ATTRIBUTES)); sa.lpSecurityDescriptor=sd; sa.bInheritHandle=0;
                string pipeName=@"\\.\pipe\LocalAI.ProcessBroker.v1";
                SafePipeHandle pipe=CreateNamedPipeW(pipeName,PIPE_ACCESS_DUPLEX,PIPE_TYPE_BYTE|PIPE_READMODE_BYTE|PIPE_WAIT|PIPE_REJECT_REMOTE_CLIENTS,1,65536,65536,0,ref sa);
                if(pipe==null || pipe.IsInvalid) throw LastError("Create fixed ProcessBroker named pipe failed.");
                if(!ConnectNamedPipe(pipe,IntPtr.Zero)) {
                    int error=Marshal.GetLastWin32Error();
                    if(error!=(int)ERROR_PIPE_CONNECTED){pipe.Dispose();throw new Win32Exception(error,"Connect fixed ProcessBroker named pipe failed.");}
                }
                return pipe;
            } finally { if(sd!=IntPtr.Zero) LocalFree(sd); }
        }
        public static int GetClientProcessId(SafePipeHandle pipe) { uint pid; if(!GetNamedPipeClientProcessId(pipe,out pid)) throw LastError("GetNamedPipeClientProcessId failed."); return checked((int)pid); }
        public static int GetServerProcessId(SafePipeHandle pipe) { uint pid; if(!GetNamedPipeServerProcessId(pipe,out pid)) throw LastError("GetNamedPipeServerProcessId failed."); return checked((int)pid); }

        private static string GetSid(SafeFileHandle process) {
            SafeFileHandle token;
            if(!OpenProcessToken(process,TOKEN_QUERY,out token)) throw LastError("OpenProcessToken for peer authentication failed.");
            try {
                int needed=0; GetTokenInformation(token,TokenUser,IntPtr.Zero,0,out needed);
                if(needed<=0) throw LastError("GetTokenInformation(TokenUser) size query failed.");
                IntPtr buffer=Marshal.AllocHGlobal(needed);
                try {
                    if(!GetTokenInformation(token,TokenUser,buffer,needed,out needed)) throw LastError("GetTokenInformation(TokenUser) failed.");
                    TOKEN_USER user=(TOKEN_USER)Marshal.PtrToStructure(buffer,typeof(TOKEN_USER));
                    return new SecurityIdentifier(user.UserSid).Value;
                } finally { Marshal.FreeHGlobal(buffer); }
            } finally { token.Dispose(); }
        }
        private static string HashFile(string path) {
            using(FileStream stream=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete))
            using(SHA256 sha=SHA256.Create()) {
                byte[] hash=sha.ComputeHash(stream); StringBuilder b=new StringBuilder();
                foreach(byte v in hash) b.Append(v.ToString("x2"));
                return b.ToString();
            }
        }
        public static BrokerPeerIdentity GetProcessIdentity(int pid) {
            SafeFileHandle process=OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION,false,(uint)pid);
            if(process==null || process.IsInvalid) throw LastError("OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION) failed for authenticated peer.");
            try {
                FILETIME creation,exit,kernel,user;
                if(!GetProcessTimes(process,out creation,out exit,out kernel,out user)) throw LastError("GetProcessTimes failed for authenticated peer.");
                StringBuilder path=new StringBuilder(32768); uint size=(uint)path.Capacity;
                if(!QueryFullProcessImageNameW(process,0,path,ref size)) throw LastError("QueryFullProcessImageNameW failed for authenticated peer.");
                uint session;
                if(!ProcessIdToSessionId((uint)pid,out session)) throw LastError("ProcessIdToSessionId failed for authenticated peer.");
                string full=Path.GetFullPath(path.ToString());
                return new BrokerPeerIdentity {
                    ProcessId=pid,ProcessCreationFileTimeUtc=creation.Value,OwnerSid=GetSid(process),
                    SessionId=checked((int)session),ExecutablePath=full,ExecutableSha256=HashFile(full)
                };
            } finally { process.Dispose(); }
        }
        public static BrokerPeerIdentity GetProcessIdentityFromHandle(SafeFileHandle process) {
            int pid=checked((int)GetProcessId(process));
            FILETIME creation,exit,kernel,user;
            if(!GetProcessTimes(process,out creation,out exit,out kernel,out user)) throw LastError("GetProcessTimes exact retained process handle failed.");
            StringBuilder path=new StringBuilder(32768); uint size=(uint)path.Capacity;
            if(!QueryFullProcessImageNameW(process,0,path,ref size)) throw LastError("QueryFullProcessImageNameW exact retained process handle failed.");
            uint session; if(!ProcessIdToSessionId((uint)pid,out session)) throw LastError("ProcessIdToSessionId exact retained process handle failed.");
            string full=Path.GetFullPath(path.ToString());
            return new BrokerPeerIdentity {ProcessId=pid,ProcessCreationFileTimeUtc=creation.Value,OwnerSid=GetSid(process),SessionId=checked((int)session),ExecutablePath=full,ExecutableSha256=HashFile(full)};
        }
        public static BrokerPeerIdentity GetCurrentProcessIdentity() { return GetProcessIdentity(System.Diagnostics.Process.GetCurrentProcess().Id); }

        private static void CreateCapturePipe(out SafeFileHandle read,out SafeFileHandle write) {
            SECURITY_ATTRIBUTES sa=new SECURITY_ATTRIBUTES(); sa.nLength=Marshal.SizeOf(typeof(SECURITY_ATTRIBUTES)); sa.lpSecurityDescriptor=IntPtr.Zero; sa.bInheritHandle=1;
            if(!CreatePipe(out read,out write,ref sa,0)) throw LastError("Create stdout/stderr capture pipe failed.");
            if(!SetHandleInformation(read,HANDLE_FLAG_INHERIT,0)) { read.Dispose();write.Dispose();throw LastError("Make Broker capture read end non-inheritable failed."); }
        }
        private static SafeFileHandle CreateChildStdin() {
            SECURITY_ATTRIBUTES sa=new SECURITY_ATTRIBUTES(); sa.nLength=Marshal.SizeOf(typeof(SECURITY_ATTRIBUTES)); sa.lpSecurityDescriptor=IntPtr.Zero; sa.bInheritHandle=1;
            SafeFileHandle h=CreateFileW("NUL",GENERIC_READ,FILE_SHARE_READ|FILE_SHARE_WRITE,ref sa,OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,IntPtr.Zero);
            if(h==null || h.IsInvalid) throw LastError("Create explicit NUL child stdin handle failed.");
            return h;
        }
        private static JOBOBJECT_EXTENDED_LIMIT_INFORMATION NewJobLimits() {
            JOBOBJECT_EXTENDED_LIMIT_INFORMATION info=new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
            info.BasicLimitInformation.LimitFlags=JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
            return info;
        }
        private static uint ReadJobFlags(SafeFileHandle job) {
            int size=Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION));
            IntPtr buffer=Marshal.AllocHGlobal(size);
            try {
                uint returned;
                if(!QueryInformationJobObject(job,JobObjectExtendedLimitInformation,buffer,(uint)size,out returned)) throw LastError("QueryInformationJobObject(ExtendedLimitInformation) failed.");
                JOBOBJECT_EXTENDED_LIMIT_INFORMATION info=(JOBOBJECT_EXTENDED_LIMIT_INFORMATION)Marshal.PtrToStructure(buffer,typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION));
                return info.BasicLimitInformation.LimitFlags;
            } finally { Marshal.FreeHGlobal(buffer); }
        }
        private static IntPtr BuildChildEnvironmentBlock(out string environmentSha256) {
            string[] allowlist=new string[] {
                "SystemRoot","WINDIR","SystemDrive","ProgramData","PATH","TEMP","TMP",
                "ComSpec","PATHEXT","USERPROFILE","HOMEDRIVE","HOMEPATH","APPDATA","LOCALAPPDATA"
            };
            SortedDictionary<string,string> values=new SortedDictionary<string,string>(StringComparer.OrdinalIgnoreCase);
            foreach(string name in allowlist) {
                string value=Environment.GetEnvironmentVariable(name);
                if(value!=null) values[name]=value;
            }
            if(!values.ContainsKey("SystemRoot") && values.ContainsKey("WINDIR")) values["SystemRoot"]=values["WINDIR"];
            if(!values.ContainsKey("SystemRoot")) throw new InvalidOperationException("The child environment allowlist has no SystemRoot.");
            StringBuilder block=new StringBuilder();
            foreach(KeyValuePair<string,string> pair in values) block.Append(pair.Key).Append('=').Append(pair.Value).Append('\0');
            block.Append('\0');
            byte[] bytes=Encoding.Unicode.GetBytes(block.ToString());
            using(SHA256 sha=SHA256.Create()) {
                byte[] hash=sha.ComputeHash(bytes);StringBuilder hex=new StringBuilder();foreach(byte value in hash)hex.Append(value.ToString("x2"));environmentSha256=hex.ToString();
            }
            IntPtr memory=Marshal.AllocHGlobal(bytes.Length);
            Marshal.Copy(bytes,0,memory,bytes.Length);
            return memory;
        }

        public static BrokerStartedProcess CreateSuspendedContainedProcess(string appPath,string commandLine,string workingDirectory,string jobIdentity,Action<string> nativeBoundary) {
            SafeFileHandle job=null,stdin=null,stdoutRead=null,stdoutWrite=null,stderrRead=null,stderrWrite=null;
            SafeFileHandle process=null,thread=null;
            IntPtr attributeList=IntPtr.Zero,jobArray=IntPtr.Zero,handleArray=IntPtr.Zero,environmentBlock=IntPtr.Zero;
            PROCESS_INFORMATION pi=new PROCESS_INFORMATION();
            bool created=false,transferred=false,attributesInitialized=false;
            try {
                job=CreateJobObjectW(IntPtr.Zero,null);
                if(job==null || job.IsInvalid) throw LastError("Create unnamed Job Object failed.");
                JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits=NewJobLimits();
                int jobSize=Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION)); IntPtr jobInfo=Marshal.AllocHGlobal(jobSize);
                try {
                    Marshal.StructureToPtr(limits,jobInfo,false);
                    if(!SetInformationJobObject(job,JobObjectExtendedLimitInformation,jobInfo,(uint)jobSize)) throw LastError("SetInformationJobObject(KILL_ON_JOB_CLOSE) failed.");
                } finally { Marshal.FreeHGlobal(jobInfo); }
                uint flags=ReadJobFlags(job);
                if((flags&JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE)==0 || (flags&(JOB_OBJECT_LIMIT_BREAKAWAY_OK|JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK))!=0) throw new InvalidOperationException("Job limits did not read back as kill-on-close with breakaway disabled.");

                CreateCapturePipe(out stdoutRead,out stdoutWrite);
                CreateCapturePipe(out stderrRead,out stderrWrite);
                stdin=CreateChildStdin();

                IntPtr size=IntPtr.Zero;
                InitializeProcThreadAttributeList(IntPtr.Zero,2,0,ref size);
                attributeList=Marshal.AllocHGlobal(size);
                if(!InitializeProcThreadAttributeList(attributeList,2,0,ref size)) throw LastError("InitializeProcThreadAttributeList failed.");
                attributesInitialized=true;
                jobArray=Marshal.AllocHGlobal(IntPtr.Size); Marshal.WriteIntPtr(jobArray,job.DangerousGetHandle());
                handleArray=Marshal.AllocHGlobal(IntPtr.Size*3);
                Marshal.WriteIntPtr(handleArray,0,stdin.DangerousGetHandle());
                Marshal.WriteIntPtr(handleArray,IntPtr.Size,stdoutWrite.DangerousGetHandle());
                Marshal.WriteIntPtr(handleArray,IntPtr.Size*2,stderrWrite.DangerousGetHandle());
                IntPtr jobAttribute=new IntPtr(PROC_THREAD_ATTRIBUTE_JOB_LIST),handleAttribute=new IntPtr(PROC_THREAD_ATTRIBUTE_HANDLE_LIST);
                if(!UpdateProcThreadAttribute(attributeList,0,jobAttribute,jobArray,new IntPtr(IntPtr.Size),IntPtr.Zero,IntPtr.Zero)) throw LastError("UpdateProcThreadAttribute(JOB_LIST) failed.");
                if(!UpdateProcThreadAttribute(attributeList,0,handleAttribute,handleArray,new IntPtr(IntPtr.Size*3),IntPtr.Zero,IntPtr.Zero)) throw LastError("UpdateProcThreadAttribute(HANDLE_LIST) failed.");

                STARTUPINFOEX startup=new STARTUPINFOEX();
                startup.StartupInfo.cb=Marshal.SizeOf(typeof(STARTUPINFOEX));
                startup.StartupInfo.dwFlags=STARTF_USESTDHANDLES;
                startup.StartupInfo.hStdInput=stdin.DangerousGetHandle();
                startup.StartupInfo.hStdOutput=stdoutWrite.DangerousGetHandle();
                startup.StartupInfo.hStdError=stderrWrite.DangerousGetHandle();
                startup.lpAttributeList=attributeList;
                StringBuilder command=new StringBuilder(commandLine);
                string environmentHash;
                environmentBlock=BuildChildEnvironmentBlock(out environmentHash);
                bool ok;
                if(IsCiBoundaryShimActive()) {
                    NativeBoundaryCallback bridge=null;
                    if(nativeBoundary!=null) bridge=delegate(string marker){nativeBoundary(marker);};
                    ok=BoundaryShimCreateProcessW(appPath,command,IntPtr.Zero,IntPtr.Zero,true,EXTENDED_STARTUPINFO_PRESENT|CREATE_SUSPENDED|CREATE_UNICODE_ENVIRONMENT,environmentBlock,workingDirectory,ref startup,out pi,bridge);
                    GC.KeepAlive(bridge);
                } else {
                    if(nativeBoundary!=null) nativeBoundary("CreateProcessWEntry");
                    ok=CreateProcessW(appPath,command,IntPtr.Zero,IntPtr.Zero,true,EXTENDED_STARTUPINFO_PRESENT|CREATE_SUSPENDED|CREATE_UNICODE_ENVIRONMENT,environmentBlock,workingDirectory,ref startup,out pi);
                }
                int createError=Marshal.GetLastWin32Error();
                if(!ok) throw new Win32Exception(createError,"CreateProcessW(EXTENDED_STARTUPINFO_PRESENT|CREATE_SUSPENDED|CREATE_UNICODE_ENVIRONMENT) failed.");
                created=true;
                // Adopt every non-zero native handle before validating the full
                // PROCESS_INFORMATION tuple so partial native returns cannot leak.
                if(pi.hProcess!=IntPtr.Zero){process=new SafeFileHandle(pi.hProcess,true);pi.hProcess=IntPtr.Zero;}
                if(pi.hThread!=IntPtr.Zero){thread=new SafeFileHandle(pi.hThread,true);pi.hThread=IntPtr.Zero;}
                if(process==null || process.IsInvalid || thread==null || thread.IsInvalid || pi.dwProcessId==0) throw new InvalidOperationException("CreateProcessW returned invalid PROCESS_INFORMATION.");
                if(nativeBoundary!=null) nativeBoundary("AfterCreateProcessWReturnBeforeVerification");

                bool inJob;
                if(!IsProcessInJob(process,job,out inJob) || !inJob) throw LastError("Exact created process is not in the creation-time Job Object.");
                BrokerPeerIdentity identity=GetProcessIdentityFromHandle(process);
                FILETIME creation,exit,kernel,user;
                if(!GetProcessTimes(process,out creation,out exit,out kernel,out user)) throw LastError("GetProcessTimes exact created process handle failed.");
                if(identity.ProcessId!=checked((int)GetProcessId(process)) || identity.ProcessCreationFileTimeUtc!=creation.Value) throw new InvalidOperationException("Created child PID/creation identity readback mismatch.");
                uint verifiedFlags=ReadJobFlags(job);
                if((verifiedFlags&JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE)==0 || (verifiedFlags&(JOB_OBJECT_LIMIT_BREAKAWAY_OK|JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK))!=0) throw new InvalidOperationException("Created child Job limit readback failed.");

                BrokerStartedProcess result=new BrokerStartedProcess {
                    ProcessHandle=process,PrimaryThreadHandle=thread,JobHandle=job,
                    StdoutReadHandle=stdoutRead,StderrReadHandle=stderrRead,
                    ProcessId=identity.ProcessId,ProcessCreationFileTimeUtc=creation.Value,
                    JobIdentity=jobIdentity,JobLimitFlags=verifiedFlags,EnvironmentIdentitySha256=environmentHash,IsInJob=true
                };
                process=null;thread=null;job=null;stdoutRead=null;stderrRead=null;
                transferred=true;
                return result;
            } catch {
                if(created && job!=null && !job.IsInvalid) { try { TerminateJobObject(job,0xB1); } catch {} }
                else if(process!=null && !process.IsInvalid) { try { TerminateProcess(process,0xB0);WaitForSingleObject(process,5000); } catch {} }
                throw;
            } finally {
                if(attributesInitialized && attributeList!=IntPtr.Zero) { try { DeleteProcThreadAttributeList(attributeList); } catch {} }
                if(attributeList!=IntPtr.Zero) Marshal.FreeHGlobal(attributeList);
                if(jobArray!=IntPtr.Zero) Marshal.FreeHGlobal(jobArray);
                if(handleArray!=IntPtr.Zero) Marshal.FreeHGlobal(handleArray);
                if(environmentBlock!=IntPtr.Zero) Marshal.FreeHGlobal(environmentBlock);
                if(stdin!=null) stdin.Dispose();
                if(stdoutWrite!=null) stdoutWrite.Dispose();
                if(stderrWrite!=null) stderrWrite.Dispose();
                if(!transferred) {
                    if(process!=null) process.Dispose();
                    if(thread!=null) thread.Dispose();
                    if(job!=null) job.Dispose();
                    if(stdoutRead!=null) stdoutRead.Dispose();
                    if(stderrRead!=null) stderrRead.Dispose();
                }
            }
        }
        public static long DuplicateRestrictedObserverToProcess(int targetPid,SafeFileHandle sourceProcessHandle) {
            SafeFileHandle target=OpenProcess(PROCESS_DUP_HANDLE,false,(uint)targetPid);
            if(target==null || target.IsInvalid) throw LastError("OpenProcess(PROCESS_DUP_HANDLE) for authenticated HGC failed.");
            try {
                IntPtr remote;
                uint rights=SYNCHRONIZE|PROCESS_QUERY_LIMITED_INFORMATION;
                if(!DuplicateHandle(GetCurrentProcess(),sourceProcessHandle,target.DangerousGetHandle(),out remote,rights,false,0)) throw LastError("DuplicateHandle(restricted observer) failed.");
                return remote.ToInt64();
            } finally { target.Dispose(); }
        }
        public static uint ResumePrimaryThreadOnce(SafeFileHandle thread,Action<string> nativeBoundary) {
            uint result;
            if(IsCiBoundaryShimActive()) {
                NativeBoundaryCallback bridge=null;
                if(nativeBoundary!=null) bridge=delegate(string marker){nativeBoundary(marker);};
                result=BoundaryShimResumeThread(thread,bridge);
                GC.KeepAlive(bridge);
            } else {
                if(nativeBoundary!=null) nativeBoundary("ResumeThreadApiEntered");
                result=ResumeThread(thread);
            }
            if(result==0xffffffff) throw LastError("ResumeThread failed.");
            // In TestHarness mode this callback occurs only after the shim's
            // native-result-held callback has returned and the P/Invoke result
            // has reached ProcessFactory. T36 point 8 is therefore distinct
            // from point 7/14 and precedes Broker durable return evidence.
            if(nativeBoundary!=null) nativeBoundary("ResumeThreadApiReturned:"+result.ToString());
            return result;
        }
        public static bool IsProcessExited(SafeFileHandle process) { return WaitForSingleObject(process,0)==WAIT_OBJECT_0; }
        public static uint GetExactProcessExitCode(SafeFileHandle process) { uint code; if(!GetExitCodeProcess(process,out code)) throw LastError("GetExitCodeProcess on exact observer failed."); return code; }
        public static uint GetJobActiveProcessCount(SafeFileHandle job) {
            int size=Marshal.SizeOf(typeof(JOBOBJECT_BASIC_ACCOUNTING_INFORMATION)); IntPtr buffer=Marshal.AllocHGlobal(size);
            try {
                uint returned;
                if(!QueryInformationJobObject(job,JobObjectBasicAccountingInformation,buffer,(uint)size,out returned)) throw LastError("QueryInformationJobObject(AccountingInformation) failed.");
                JOBOBJECT_BASIC_ACCOUNTING_INFORMATION info=(JOBOBJECT_BASIC_ACCOUNTING_INFORMATION)Marshal.PtrToStructure(buffer,typeof(JOBOBJECT_BASIC_ACCOUNTING_INFORMATION));
                return info.ActiveProcesses;
            } finally { Marshal.FreeHGlobal(buffer); }
        }
        public static bool TerminateExactJobAndWait(SafeFileHandle job,int timeoutMilliseconds) {
            if(!TerminateJobObject(job,0xB2)) throw LastError("TerminateJobObject exact retained Job failed.");
            DateTime deadline=DateTime.UtcNow.AddMilliseconds(timeoutMilliseconds);
            while(DateTime.UtcNow<deadline) { if(GetJobActiveProcessCount(job)==0) return true; Thread.Sleep(25); }
            return GetJobActiveProcessCount(job)==0;
        }
        public static Task<BrokerCaptureResult> StartCapture(SafeFileHandle readHandle,string path) {
            return Task.Factory.StartNew(() => {
                long bytes=0;
                using(FileStream input=new FileStream(readHandle,FileAccess.Read,8192,false))
                using(FileStream output=new FileStream(path,FileMode.CreateNew,FileAccess.Write,FileShare.Read)) {
                    byte[] buffer=new byte[8192]; int n;
                    while((n=input.Read(buffer,0,buffer.Length))>0){output.Write(buffer,0,n);bytes+=n;}
                    output.Flush(true);
                }
                string hash;
                using(FileStream f=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.Read))
                using(SHA256 sha=SHA256.Create()) {
                    byte[] h=sha.ComputeHash(f);StringBuilder b=new StringBuilder();foreach(byte v in h)b.Append(v.ToString("x2"));hash=b.ToString();
                }
                return new BrokerCaptureResult{Path=path,Bytes=bytes,Sha256=hash,Durable=true};
            },TaskCreationOptions.LongRunning);
        }
        public static void TerminatePeerProcessForTest(int pid) {
            SafeFileHandle process=OpenProcess(0x0001,false,(uint)pid);
            if(process==null || process.IsInvalid) throw LastError("OpenProcess(PROCESS_TERMINATE) for HGC-loss test barrier failed.");
            try {
                if(!TerminateProcess(process,0xB4)) throw LastError("TerminateProcess for HGC-loss test barrier failed.");
                if(WaitForSingleObject(process,5000)!=WAIT_OBJECT_0) throw new InvalidOperationException("HGC-loss test barrier did not confirm exact peer exit.");
            } finally { process.Dispose(); }
        }
        public static bool WaitForJobEmpty(SafeFileHandle job,int timeoutMilliseconds) {
            DateTime deadline=DateTime.UtcNow.AddMilliseconds(timeoutMilliseconds);
            while(DateTime.UtcNow<deadline){if(GetJobActiveProcessCount(job)==0)return true;Thread.Sleep(25);}
            return GetJobActiveProcessCount(job)==0;
        }
        public static void CloseRemoteHandle(int targetPid,long remoteHandle) {
            SafeFileHandle target=OpenProcess(PROCESS_DUP_HANDLE,false,(uint)targetPid);
            if(target==null || target.IsInvalid) return;
            try {
                IntPtr localDuplicate;
                using(SafeFileHandle remote=new SafeFileHandle(new IntPtr(remoteHandle),false)) {
                    if(!DuplicateHandle(target.DangerousGetHandle(),remote,GetCurrentProcess(),out localDuplicate,0,false,0x00000001)) throw LastError("DuplicateHandle(DUPLICATE_CLOSE_SOURCE) failed.");
                }
                if(localDuplicate!=IntPtr.Zero) CloseHandle(localDuplicate);
            } finally { target.Dispose(); }
        }
        public static string GetProcessImagePathFromHandle(SafeFileHandle process) {
            StringBuilder path=new StringBuilder(32768);uint size=(uint)path.Capacity;
            if(!QueryFullProcessImageNameW(process,0,path,ref size)) throw LastError("QueryFullProcessImageNameW on exact observer handle failed.");
            return path.ToString();
        }
    }
}
'@
    $shimPath = ''
    if ($env:LOCALAI_P6B_TEST_HARNESS -eq '1') {
        if ($env:GITHUB_ACTIONS -ne 'true' -or [string]::IsNullOrWhiteSpace($env:LOCALAI_P6B_NATIVE_BOUNDARY_SHIM_PATH)) {
            throw 'P6B CI TestHarness requires an explicit compiled native boundary shim path.'
        }
        $shimPath = [IO.Path]::GetFullPath($env:LOCALAI_P6B_NATIVE_BOUNDARY_SHIM_PATH)
    } else {
        $shimPath = 'C:\__LOCALAI_P6B_BOUNDARY_SHIM_NOT_LOADED__.dll'
    }
    $escapedShimPath = $shimPath.Replace('\','\\').Replace('"','\"')
    $source = $source.Replace('__BOUNDARY_SHIM_PATH__',$escapedShimPath)
    Add-Type -TypeDefinition $source -Language CSharp -ErrorAction Stop
}
function Get-LocalAIProcessBrokerNativeIdentity {
    return [LocalAI.ProcessBroker.ProcessBrokerNative]::GetCurrentProcessIdentity()
}
function Get-LocalAIProcessBrokerPeerIdentity {
    param([Microsoft.Win32.SafeHandles.SafePipeHandle]$Pipe,[ValidateSet('Client','Server')][string]$Peer)
    $pidValue=if($Peer -eq 'Client'){[LocalAI.ProcessBroker.ProcessBrokerNative]::GetClientProcessId($Pipe)}else{[LocalAI.ProcessBroker.ProcessBrokerNative]::GetServerProcessId($Pipe)}
    return [LocalAI.ProcessBroker.ProcessBrokerNative]::GetProcessIdentity($pidValue)
}
