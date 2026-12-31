unit ManagedProcess;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, Process;
type
  TProcessOutput=class
  private
    FBuffer:RawByteString;
    FStart,FCount:SizeInt;
  public
    constructor Create(Capacity:SizeInt; const Initial:string='');
    procedure Append(const Buffer; Count:SizeInt);
    function Text:string;
  end;
  TManagedProcess=class(TProcess)
  private
    procedure AfterFork(Sender:TObject);
  public
    StartupMarker:string;
    StartupTimeoutMS:QWord;
    constructor Create(AOwner:TComponent); override;
    function Capture(var Log:string; Capacity:SizeInt; TimeoutMS:QWord; CombineErrors:Boolean=True):SizeInt;
    procedure Cancel;
  end;
implementation
uses SysUtils, StrUtils {$IFDEF UNIX}, BaseUnix{$ENDIF}{$IFDEF LINUX}, DynLibs{$ENDIF};
{$IFDEF LINUX}
var CloseFrom:procedure(First:Integer); cdecl;
{$ENDIF}
constructor TProcessOutput.Create(Capacity:SizeInt; const Initial:string);
begin
  inherited Create;
  if Capacity<=0 then raise ERangeError.Create('Output capacity must be positive');
  SetLength(FBuffer,Capacity);
  if Initial<>'' then Append(Initial[1],Length(Initial));
end;
procedure TProcessOutput.Append(const Buffer; Count:SizeInt);
var Capacity,Index,First,Discard:SizeInt; Data:PByte;
begin
  if Count<=0 then Exit;
  Capacity:=Length(FBuffer); Data:=@Buffer;
  if Count>=Capacity then begin
    Inc(Data,Count-Capacity); Move(Data^,FBuffer[1],Capacity);
    FStart:=0; FCount:=Capacity; Exit;
  end;
  Discard:=FCount+Count-Capacity;
  if Discard>0 then begin FStart:=(FStart+Discard) mod Capacity; Dec(FCount,Discard); end;
  Index:=(FStart+FCount) mod Capacity; First:=Count;
  if First>Capacity-Index then First:=Capacity-Index;
  Move(Data^,FBuffer[Index+1],First);
  if First<Count then begin Inc(Data,First); Move(Data^,FBuffer[1],Count-First); end;
  Inc(FCount,Count);
end;
function TProcessOutput.Text:string;
var Skip,First,Capacity:SizeInt;
begin
  Capacity:=Length(FBuffer); Skip:=0;
  { Trimming a UTF-8 tail keeps the first complete character. }
  while (Skip<FCount) and ((Ord(FBuffer[(FStart+Skip) mod Capacity+1]) and $C0)=$80) do Inc(Skip);
  SetLength(Result,FCount-Skip); if Result='' then Exit;
  First:=Capacity-(FStart+Skip) mod Capacity;
  if First>Length(Result) then First:=Length(Result);
  Move(FBuffer[(FStart+Skip) mod Capacity+1],Result[1],First);
  if First<Length(Result) then Move(FBuffer[1],Result[First+1],Length(Result)-First);
end;
constructor TManagedProcess.Create(AOwner:TComponent);
begin
  inherited;
  {$IFDEF UNIX}OnForkEvent:=@AfterFork;{$ENDIF}
end;
procedure TManagedProcess.AfterFork(Sender:TObject);
{$IFDEF UNIX}var Limit:TRLimit; I:Integer;{$ENDIF}
begin
  {$IFDEF UNIX}
  if fpSetSid<0 then fpExit(127);
  { The standard streams are connected. Inheriting other handles would
    prolong file locks and keep unrelated jobs' pipes open. }
  {$IFDEF LINUX}if Assigned(CloseFrom) then begin CloseFrom(3); Exit; end;{$ENDIF}
  if (fpGetRLimit(RLIMIT_NOFILE,@Limit)=0) and (Limit.rlim_cur<=High(Integer)) then
    for I:=3 to Integer(Limit.rlim_cur)-1 do fpClose(I);
  {$ENDIF}
end;
function TManagedProcess.Capture(var Log:string; Capacity:SizeInt; TimeoutMS:QWord; CombineErrors:Boolean):SizeInt;
var Buffer:array[0..8191] of Byte; Received:SizeInt; Started:QWord; Captured:TProcessOutput;
    {$IFDEF UNIX}Attempts:Integer;{$ENDIF}
begin
  Result:=0; Started:=GetTickCount64;
  Options:=[poUsePipes,poNoConsole];
  if CombineErrors then Options:=Options+[poStderrToOutput];
  {$IFDEF UNIX}Attempts:=0;{$ENDIF}
  repeat
    if (GetCurrentThreadID<>MainThreadID) and TThread.CheckTerminated then raise EProcess.Create('Cancelled');
    try
      Execute;
      Break;
    except
      on E:EProcess do begin
        {$IFDEF UNIX}
        { A resource shortage before fork is transient. A running program
          may have side effects and must execute exactly once. }
        if (ProcessID=0) and (fpGetErrno in [ESysEAGAIN,ESysENOMEM]) and
           (Attempts<3) and (GetTickCount64-Started+100<TimeoutMS) then begin
          CloseInput; CloseOutput; CloseStderr;
          Inc(Attempts); Sleep(30*Attempts); Continue;
        end;
        {$ENDIF}
        raise EProcess.CreateFmt('Could not start %s. %s',[ExtractFileName(Executable),E.Message]);
      end;
    end;
  until False;
  CloseInput;
  Captured:=TProcessOutput.Create(Capacity,Log);
  try
    repeat
      if (GetCurrentThreadID<>MainThreadID) and TThread.CheckTerminated then begin Cancel; raise EProcess.Create('Cancelled'); end;
      if GetTickCount64-Started>TimeoutMS then begin
        { A shared log may contain the same message from an earlier pass. }
        if (StartupTimeoutMS>TimeoutMS) and (StartupMarker<>'') and
           (Pos(StartupMarker,RightStr(Captured.Text,Result))>0) then TimeoutMS:=StartupTimeoutMS
        else begin
          Cancel; raise EProcess.CreateFmt('%s timed out after %d ms',[ExtractFileName(Executable),TimeoutMS]);
        end;
      end;
      if not CombineErrors and (Stderr.NumBytesAvailable>0) then Stderr.Read(Buffer,SizeOf(Buffer));
      if Output.NumBytesAvailable>0 then begin
        Received:=Output.Read(Buffer,SizeOf(Buffer));
        Captured.Append(Buffer,Received);
        if Result<Capacity then Inc(Result,Received);
      end else if Running then begin if CombineErrors then Sleep(10) else Sleep(2); end
      else if Output.NumBytesAvailable=0 then Break;
    until False;
  finally
    try Log:=Captured.Text; finally Captured.Free; end;
  end;
  if Result>Length(Log) then Result:=Length(Log);
end;
procedure TManagedProcess.Cancel;
{$IFDEF MSWINDOWS}var Killer:TProcess;{$ENDIF}
begin
  if ProcessID<=0 then Exit;
  {$IFDEF UNIX}
  { Stop child processes in the same session. }
  fpKill(-ProcessID,SIGKILL);
  {$ENDIF}
  {$IFDEF MSWINDOWS}
  Killer:=TProcess.Create(nil);
  try
    Killer.Executable:=IncludeTrailingPathDelimiter(GetEnvironmentVariable('SystemRoot'))+'System32\taskkill.exe';
    Killer.Parameters.Add('/PID'); Killer.Parameters.Add(IntToStr(ProcessID)); Killer.Parameters.Add('/T'); Killer.Parameters.Add('/F');
    Killer.Options:=[poWaitOnExit,poNoConsole];
    try Killer.Execute; except { Fall back to the parent if taskkill is unavailable. } end;
  finally Killer.Free; end;
  {$ENDIF}
  if Running then Terminate(1); WaitOnExit;
end;
{$IFDEF LINUX}
initialization
  Pointer(CloseFrom):=GetProcedureAddress(NilHandle,'closefrom');
{$ENDIF}
end.
