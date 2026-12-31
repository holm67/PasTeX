unit TeXFileSearch;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
function BibliographySearchPath(BibTeX:Boolean):string;
function TeXToolOutput(const ProgramName:string; const Arguments:array of string):string;
function SearchTeXFile(const Name:string):string;
procedure MaintainTeXFileSearch(Scrolling:Boolean=False);
procedure CloseTeXFileSearch;
implementation
uses SysUtils, Process, ManagedProcess{$IFDEF LINUX}, Dynlibs, BaseUnix{$ENDIF};
{$IFDEF LINUX}
const SearchArgument='--pastex-tex-file-search';
      PacketSize=8192;
      CloseOnExec=1;
      BibStylePath=#1'bst';
      TeXStylePath=#1'tex';
type
  TNewInstance=function:Pointer; cdecl;
  TFinish=procedure(Instance:Pointer); cdecl;
  TProgramName=procedure(Instance:Pointer; Executable,Name:PChar); cdecl;
  TInitFormat=function(Instance:Pointer; Format:Integer):PChar; cdecl;
  TResetProgram=procedure(Instance:Pointer; ProgramName:PChar); cdecl;
  TFindFile=function(Instance:Pointer; Name:PChar; Format,MustExist:Integer):PChar; cdecl;
  TFree=procedure(Value:Pointer); cdecl;
var
  Lock:TRTLCriticalSection;
  LibraryHandle:TLibHandle=NilHandle;
  Instance:Pointer;
  Finish:TFinish;
  FindFile:TFindFile;
  ResetProgram:TResetProgram;
  InitFormat:TInitFormat;
  FreeString:TFree;
  Resolver:TProcess;
  ResolverDirectory:string;
  ResolverUnavailable,Closing:Boolean;
  NextMaintenance:QWord;
function FileFormat(const Name:string):Integer;
begin
  { Stable values of kpse_file_format_type in TeX Live's types.h. }
  if Name=BibStylePath then Exit(7);
  if Name=TeXStylePath then Exit(26);
  if Name='SYMLIST.gz' then Exit(27);
  case LowerCase(ExtractFileExt(Name)) of
    '.tfm':Result:=3; '.afm':Result:=4; '.bib':Result:=6; '.bst':Result:=7;
    '.map':Result:=11;
    '.pfb','.pfa':Result:=32; '.vf':Result:=33; '.ttf','.ttc':Result:=36;
    '.enc':Result:=44; '.otf':Result:=47;
    '.tex','.sty','.cls','.clo','.fd','.def','.cfg','.ltx','.bbx','.cbx',
    '.ldf','.src','.aux','.bbl':Result:=26;
    else Result:=-1;
  end;
end;
procedure InitializeSearch;
var NewInstance:TNewInstance; ProgramName:TProgramName; Executable:string;
begin
  Executable:=FileSearch('kpsewhich',GetEnvironmentVariable('PATH'));
  if Executable='' then Exit;
  LibraryHandle:=LoadLibrary('libkpathsea.so.6');
  if LibraryHandle=NilHandle then LibraryHandle:=LoadLibrary('libkpathsea.so');
  if LibraryHandle=NilHandle then Exit;
  Pointer(NewInstance):=GetProcedureAddress(LibraryHandle,'kpathsea_new');
  Pointer(Finish):=GetProcedureAddress(LibraryHandle,'kpathsea_finish');
  Pointer(ProgramName):=GetProcedureAddress(LibraryHandle,'kpathsea_set_program_name');
  Pointer(InitFormat):=GetProcedureAddress(LibraryHandle,'kpathsea_init_format');
  Pointer(ResetProgram):=GetProcedureAddress(LibraryHandle,'kpathsea_reset_program_name');
  Pointer(FindFile):=GetProcedureAddress(LibraryHandle,'kpathsea_find_file');
  Pointer(FreeString):=GetProcedureAddress(LibraryHandle,'free');
  if Assigned(NewInstance) and Assigned(Finish) and Assigned(ProgramName) and
     Assigned(FindFile) and Assigned(FreeString) then begin
    Instance:=NewInstance();
    if Instance<>nil then ProgramName(Instance,PChar(Executable),'kpsewhich');
  end;
end;
{ Each lookup waits for its reply. Empty requests keep the index warm while
  scrolling and can arrive in the same read as the next file name. }
function ReadPacket(Handle,Timeout:LongInt; out Value:string):Boolean;
var Buffer:array[0..PacketSize-1] of Char; Watch:TPollFD; Deadline,Now:QWord;
    Count,Used,Start:LongInt;
begin
  Result:=False; Used:=0; Watch.fd:=Handle; Watch.events:=POLLIN;
  Deadline:=GetTickCount64+Timeout;
  repeat
    Count:=fpPoll(@Watch,1,Timeout);
    if Count>0 then Count:=fpRead(Handle,Buffer[Used],SizeOf(Buffer)-Used);
    if Count>0 then begin
      Inc(Used,Count);
      if Buffer[Used-1]=#0 then begin
        Start:=0; while (Start<Used-1) and (Buffer[Start]=#0) do Inc(Start);
        SetString(Value,@Buffer[Start],Used-Start-1); Exit(True);
      end;
      if Used=SizeOf(Buffer) then Exit;
    end else if (Count=0) or (fpGetErrNo<>ESysEINTR) then Exit;
    Now:=GetTickCount64; if Now>=Deadline then Exit;
    Timeout:=Deadline-Now;
  until False;
end;
function SendRequest(const Name:string):Boolean;
var Mask,Previous:TSigSet; NoWait:TTimeSpec; Request:string; Count:LongInt;
begin
  { The helper can time out between the liveness check and this write.
    Confine SIGPIPE handling to the calling thread. }
  Result:=False; Request:=Name+#0; fpSigEmptySet(Mask); fpSigAddSet(Mask,SIGPIPE);
  if fpSigProcMask(SIG_BLOCK,Mask,Previous)<>0 then Exit;
  try
    repeat Count:=fpWrite(Resolver.Input.Handle,Request[1],Length(Request));
    until (Count>=0) or (fpGetErrNo<>ESysEINTR);
    if (Count<0) and (fpGetErrNo=ESysEPIPE) and (fpSigIsMember(Previous,SIGPIPE)=0) then begin
      NoWait:=Default(TTimeSpec);
      repeat Count:=fpSigTimedWait(Mask,nil,@NoWait); until (Count>=0) or (fpGetErrNo<>ESysEINTR);
      Exit;
    end;
    Result:=Count=Length(Request);
  finally fpSigProcMask(SIG_SETMASK,@Previous,nil); end;
end;
procedure ServeSearch;
var Format:LongInt; Name,Reply:string; Found:PChar;
begin
  InitializeSearch;
  try
    while ReadPacket(StdInputHandle,2000,Name) do begin
      if Name='' then Continue;
      Format:=FileFormat(Name); Reply:=#2;
      if (Instance<>nil) and (Format>=0) then begin
        if (Name=BibStylePath) or (Name=TeXStylePath) then begin
          if Assigned(ResetProgram) and Assigned(InitFormat) then begin
            if Name=BibStylePath then ResetProgram(Instance,'bibtex') else ResetProgram(Instance,'latex');
            Found:=InitFormat(Instance,Format);
            if Found<>nil then Reply:=#1+string(Found);
            ResetProgram(Instance,'kpsewhich');
          end;
        end else begin
          Reply:=#1; Found:=FindFile(Instance,PChar(Name),Format,0);
          if Found<>nil then try Reply:=Reply+string(Found); finally FreeString(Found); end;
        end;
      end;
      Reply:=Reply+#0;
      if (Length(Reply)>PacketSize) or (fpWrite(StdOutputHandle,Reply[1],Length(Reply))<>Length(Reply)) then Exit;
      if Instance=nil then Exit;
    end;
  finally
    if Instance<>nil then Finish(Instance);
    if LibraryHandle<>NilHandle then UnloadLibrary(LibraryHandle);
  end;
end;
procedure StopResolver;
begin
  if Resolver=nil then Exit;
  Resolver.CloseInput;
  if Resolver.Running and not Resolver.WaitOnExit(100) and Resolver.Running then begin
    fpKill(Resolver.ProcessID,SIGKILL); Resolver.WaitOnExit;
  end;
  FreeAndNil(Resolver);
end;
function StartResolver(const Directory:string):Boolean;
begin
  Resolver:=TManagedProcess.Create(nil);
  try
    Resolver.Executable:='/proc/self/exe'; Resolver.Parameters.Add(SearchArgument);
    Resolver.CurrentDirectory:=Directory; Resolver.Options:=[poUsePipes]; Resolver.Execute;
    fpFcntl(Resolver.Input.Handle,F_SetFl,O_NONBLOCK);
    fpFcntl(Resolver.Input.Handle,F_SetFd,CloseOnExec);
    fpFcntl(Resolver.Output.Handle,F_SetFd,CloseOnExec);
    fpFcntl(Resolver.Stderr.Handle,F_SetFd,CloseOnExec);
    ResolverDirectory:=Directory; Result:=True;
  except FreeAndNil(Resolver); Result:=False; end;
end;
function ResolveInHelper(const Name:string; out Path:string):Boolean;
var I:Integer; Directory,Reply:string;
begin
  Result:=False; Path:='';
  if (Length(Name)>=PacketSize) or (FileFormat(Name)<0) then Exit;
  Directory:=GetCurrentDir;
  EnterCriticalSection(Lock);
  try
    if Closing then Exit(True);
    if ResolverUnavailable then Exit;
    for I:=1 to 2 do begin
      if (Resolver<>nil) and ((ResolverDirectory<>Directory) or not Resolver.Running) then StopResolver;
      if (Resolver=nil) and not StartResolver(Directory) then Exit;
      if SendRequest(Name) and ReadPacket(Resolver.Output.Handle,5000,Reply) then begin
        if (Reply='') or (Reply[1]<>#1) then begin
          if (Name<>BibStylePath) and (Name<>TeXStylePath) then begin ResolverUnavailable:=True; StopResolver; end;
          Exit;
        end;
        Path:=Copy(Reply,2,MaxInt); Exit(True);
      end;
      StopResolver;
    end;
  finally LeaveCriticalSection(Lock); end;
end;
{$ENDIF}
procedure MaintainTeXFileSearch(Scrolling:Boolean);
{$IFDEF LINUX}
var Now:QWord;
{$ENDIF}
begin
  {$IFDEF LINUX}
  if TryEnterCriticalSection(Lock)=0 then Exit;
  try
    Now:=GetTickCount64;
    if (Resolver=nil) or (Now<NextMaintenance) then Exit;
    NextMaintenance:=Now+500;
    if not Resolver.Running then StopResolver
    else if Scrolling then begin
      { Scroll bursts can expose new fonts after several cached paragraphs. }
      if not SendRequest('') then StopResolver;
    end;
  finally LeaveCriticalSection(Lock); end;
  {$ENDIF}
end;
procedure CloseTeXFileSearch;
begin
  {$IFDEF LINUX}
  EnterCriticalSection(Lock);
  try Closing:=True; StopResolver; finally LeaveCriticalSection(Lock); end;
  {$ENDIF}
end;
function TeXToolOutput(const ProgramName:string; const Arguments:array of string):string;
const Limit=131072;
var Tool:TManagedProcess; Arg:string;
begin
  Result:='';
  if GetEnvironmentVariable('PASTEX_DISABLE_TEX_LOOKUP')='1' then Exit;
  Tool:=TManagedProcess.Create(nil);
  try
    Tool.Executable:=ProgramName;
    for Arg in Arguments do Tool.Parameters.Add(Arg);
    try
      if (Tool.Capture(Result,Limit,2500,False)>=Limit) or (Tool.ExitStatus<>0) then Exit('');
      Result:=Trim(Result);
    except on E:EProcess do Result:=''; on E:EOSError do Result:=''; end;
  finally Tool.Free; end;
end;
function BibliographySearchPath(BibTeX:Boolean):string;
begin
  if GetEnvironmentVariable('PASTEX_DISABLE_TEX_LOOKUP')='1' then Exit('');
  {$IFDEF LINUX}
  if BibTeX then begin
    if ResolveInHelper(BibStylePath,Result) then Exit;
  end else if ResolveInHelper(TeXStylePath,Result) then Exit;
  {$ENDIF}
  if BibTeX then Result:=TeXToolOutput('kpsewhich',['--progname=bibtex','--show-path=bst'])
  else Result:=TeXToolOutput('kpsewhich',['--progname=latex','--show-path=tex']);
end;
function SearchTeXFile(const Name:string):string;
begin
  Result:=''; if (Name='') or (Pos(#0,Name)>0) or (GetEnvironmentVariable('PASTEX_DISABLE_TEX_LOOKUP')='1') then Exit;
  {$IFDEF LINUX}
  if not ResolveInHelper(Name,Result) then
  {$ENDIF}
  if Name='SYMLIST.gz' then Result:=TeXToolOutput('kpsewhich',['--format=TeX system documentation',Name])
  else Result:=TeXToolOutput('kpsewhich',['--',Name]);
  if (Result<>'') and not FileExists(Result) then Result:='';
end;
{$IFDEF LINUX}
initialization
  InitCriticalSection(Lock);
  { Keep the installation index in the resolver process. The kernel releases
    its complete allocation when the request pipe becomes idle. }
  if (ParamCount=1) and (ParamStr(1)=SearchArgument) then begin ServeSearch; Halt(0); end;
finalization
  CloseTeXFileSearch;
  DoneCriticalSection(Lock);
{$ENDIF}
end.
