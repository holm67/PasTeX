unit AtomicFiles;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, IniFiles;
type
  { A staged write stays beside its destination until Commit. }
  TStagedFile=class
  private
    FTarget,FTemporary:string;
    function OpenTemporary(const Path:string; Document:Boolean):TFileStream;
  public
    constructor Create(const Path,Data:string; Document:Boolean=True); overload;
    constructor Create(const Path:string; Source:TStream); overload;
    destructor Destroy; override;
    procedure Commit;
  end;
procedure SaveTextFile(const Path,Data:string; Document:Boolean=True);
function DocumentFileID(const Path:string):string;
function EditSettings(Options:TIniFileOptions=[]):TIniFile;
implementation
uses SysUtils{$IFDEF MSWINDOWS}, Windows{$ENDIF}{$IFDEF UNIX}, BaseUnix{$ENDIF};

type
  { Only an explicit UpdateFile commits the batch. Exceptions during a
    preference change leave the previous settings intact. }
  TSettingsUpdate=class(TMemIniFile)
  private
    Closing:Boolean;
  public
    procedure UpdateFile; override;
    destructor Destroy; override;
  end;
function EditSettings(Options:TIniFileOptions):TIniFile;
begin
  Result:=TSettingsUpdate.Create(GetAppConfigFile(False),Options+[ifoStripQuotes]);
end;
destructor TSettingsUpdate.Destroy;
begin
  Closing:=True;
  inherited Destroy;
end;
procedure TSettingsUpdate.UpdateFile;
var Target:string; Stage:TStagedFile;
begin
  if Closing or not Dirty then Exit;
  Target:=FileName;
  ForceDirectories(ExtractFileDir(Target));
  Stage:=TStagedFile.Create(Target,'',False);
  try
    Rename(Stage.FTemporary,False);
    try inherited UpdateFile; finally Rename(Target,False); end;
    Stage.Commit;
  finally Stage.Free; end;
end;

function DocumentFileID(const Path:string):string;
{$IFDEF UNIX}var Info:Stat;{$ENDIF}
begin
  {$IFDEF UNIX}
  if fpStat(Path,Info)=0 then Exit(IntToHex(Info.st_dev,16)+IntToHex(Info.st_ino,16));
  {$ENDIF}
  Result:=ExpandFileName(Path);
  {$IFDEF MSWINDOWS}Result:=UpperCase(Result);{$ENDIF}
end;

function DocumentPath(const Path:string):string;
var Link:RawByteString; Depth:Integer;
begin
  Result:=ExpandFileName(Path);
  for Depth:=1 to 40 do begin
    if not FileGetSymLinkTarget(Result,Link) then Exit;
    if (ExtractFileDrive(Link)='') and (Link<>'') and not (Link[1] in ['/','\']) then
      Link:=ExtractFilePath(Result)+Link;
    Result:=ExpandFileName(Link);
  end;
  raise EInOutError.Create('Too many symbolic links in '+Path);
end;

function TStagedFile.OpenTemporary(const Path:string; Document:Boolean):TFileStream;
var ID:TGUID; Mode:Cardinal;
    {$IFDEF UNIX}Info:Stat; Preserve:Boolean;{$ENDIF}
begin
  Mode:=&600; FTarget:=Path;
  {$IFDEF UNIX}Preserve:=False;{$ENDIF}
  if Document then begin
    FTarget:=DocumentPath(Path); Mode:=&666;
    {$IFDEF UNIX}
    Preserve:=fpStat(FTarget,Info)=0;
    if Preserve then begin
      Mode:=Info.st_mode and &777;
      if not fpS_ISREG(Info.st_mode) or (Mode and &222=0) or (fpAccess(FTarget,W_OK)<>0) then
        raise EInOutError.Create('Choose a writable file to save '+Path);
    end;
    {$ENDIF}
  end;
  CreateGUID(ID);
  FTemporary:=ExtractFilePath(FTarget)+'.pastex-'+GUIDToString(ID)+'.tmp';
  Result:=TFileStream.Create(FTemporary,fmCreate,Mode);
  {$IFDEF UNIX}
  if Preserve and (fpChmod(FTemporary,Mode)<>0) then begin Result.Free; RaiseLastOSError; end;
  {$ENDIF}
end;

constructor TStagedFile.Create(const Path,Data:string; Document:Boolean);
var Output:TFileStream;
begin
  inherited Create;
  Output:=OpenTemporary(Path,Document);
  try
    if Data<>'' then Output.WriteBuffer(Data[1],Length(Data));
    if Document and not FileFlush(Output.Handle) then RaiseLastOSError;
  finally Output.Free; end;
end;

constructor TStagedFile.Create(const Path:string; Source:TStream);
var Output:TFileStream;
begin
  inherited Create;
  Output:=OpenTemporary(Path,False);
  try Output.CopyFrom(Source,0); finally Output.Free; end;
end;

destructor TStagedFile.Destroy;
begin
  if FTemporary<>'' then SysUtils.DeleteFile(FTemporary);
  inherited Destroy;
end;

procedure TStagedFile.Commit;
begin
  {$IFDEF MSWINDOWS}
  if not MoveFileExW(PWideChar(UTF8Decode(FTemporary)),PWideChar(UTF8Decode(FTarget)),
    MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then RaiseLastOSError;
  {$ELSE}
  if not RenameFile(FTemporary,FTarget) then
    raise EInOutError.CreateFmt('Cannot save %s. %s',[FTarget,SysErrorMessage(GetLastOSError)]);
  {$ENDIF}
  FTemporary:='';
end;

procedure SaveTextFile(const Path,Data:string; Document:Boolean);
var Stage:TStagedFile;
begin
  Stage:=TStagedFile.Create(Path,Data,Document);
  try Stage.Commit; finally Stage.Free; end;
end;
end.
