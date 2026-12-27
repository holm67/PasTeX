unit BundledTeX;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes;
function BundledTeXFile(const Name:string):string;
function LoadBundledText(const Name:string; Lines:TStrings):Boolean;
implementation
{$IFDEF BuildNativeFonts}
function BundledTeXFile(const Name:string):string;
begin Result:=''; end;
function LoadBundledText(const Name:string; Lines:TStrings):Boolean;
begin Result:=False; end;
{$ELSE}
uses SysUtils, Zipper, AtomicFiles, SourceBuffers;
{$R ../resources/native-fonts.res}
{$I nativefontid.inc}
type
  TFontArchive=class(TUnZipper)
  private
    Output:TMemoryStream;
    procedure Open(Sender:TObject; var Stream:TStream);
    procedure CreateFile(Sender:TObject; var Stream:TStream; Item:TFullZipFileEntry);
    procedure Done(Sender:TObject; var Stream:TStream; Item:TFullZipFileEntry);
  public
    function ReadEntry(Item:TFullZipFileEntry):TMemoryStream;
  end;
var Directory,Fallback:string; Attempted:Boolean; Lock:TRTLCriticalSection;
    Archive:TFontArchive; Names,Temporary:TStringList;
procedure TFontArchive.Open(Sender:TObject; var Stream:TStream);
begin Stream:=TResourceStream.Create(HInstance,'NATIVEFONTS',PChar(10)); end;
procedure TFontArchive.CreateFile(Sender:TObject; var Stream:TStream; Item:TFullZipFileEntry);
begin Stream:=Output; end;
procedure TFontArchive.Done(Sender:TObject; var Stream:TStream; Item:TFullZipFileEntry);
begin Stream:=nil; end;
function TFontArchive.ReadEntry(Item:TFullZipFileEntry):TMemoryStream;
begin
  { UnZipFile scans the entire directory. The embedded archive is immutable,
    so entries from Examine stay valid across input streams. }
  Output:=TMemoryStream.Create;
  try
    OpenInput;
    try UnZipOneFile(Item); finally CloseInput; end;
    Result:=Output; Result.Position:=0; Output:=nil;
  finally FreeAndNil(Output); end;
end;

function ValidFont(Entry:TFullZipFileEntry; const Path:string):Boolean;
var Sum:Cardinal;
begin
  Result:=FileExists(Path) and TryFileCRC32(Path,Entry.Size,Sum) and (Sum=Entry.CRC32);
end;

procedure InitializeFonts;
var I:Integer; Entry:TFullZipFileEntry;
begin
  Attempted:=True;
  Directory:=IncludeTrailingPathDelimiter(GetAppConfigDir(False))+'cache'+DirectorySeparator+'fonts-'+NativeFontID+DirectorySeparator;
  Archive:=TFontArchive.Create;
  Names:=TStringList.Create; Names.CaseSensitive:=True; Names.Sorted:=True;
  Archive.OnOpenInputStream:=@Archive.Open;
  Archive.OnCreateStream:=@Archive.CreateFile; Archive.OnDoneStream:=@Archive.Done;
  Archive.Examine;
  for I:=0 to Archive.Entries.Count-1 do begin
    Entry:=Archive.Entries[I];
    Names.AddObject(Entry.ArchiveFileName,Entry);
  end;
end;
function FindEntry(const Name:string):TFullZipFileEntry;
var I:Integer;
begin
  Result:=nil;
  if not Attempted then try InitializeFonts; except FreeAndNil(Names); end;
  if (Names<>nil) and Names.Find(Name,I) then Result:=TFullZipFileEntry(Names.Objects[I]);
end;
function LoadBundledText(const Name:string; Lines:TStrings):Boolean;
var Entry:TFullZipFileEntry; Input:TStream;
begin
  Result:=False;
  EnterCriticalSection(Lock);
  try
    Entry:=FindEntry(Name); if Entry=nil then Exit;
    if Lines=nil then Exit(True);
    try
      Input:=Archive.ReadEntry(Entry);
      try Lines.LoadFromStream(Input); finally Input.Free; end;
      Result:=True;
    except Lines.Clear; end;
  finally LeaveCriticalSection(Lock); end;
end;
function BundledTeXFile(const Name:string):string;
var Entry:TFullZipFileEntry; ID:TGUID; Path:string;
  function Extract(const Dir:string):Boolean;
  var Input:TStream; Stage:TStagedFile;
  begin
    Result:=False;
    try
      if not ForceDirectories(Dir) then Exit;
      Input:=Archive.ReadEntry(Entry);
      try Stage:=TStagedFile.Create(Dir+Name,Input); finally Input.Free; end;
      try Stage.Commit; Result:=True; finally Stage.Free; end;
    except on E:Exception do Exit; end;
  end;
begin
  Result:=''; if (Name='') or (ExtractFileName(Name)<>Name) then Exit;
  EnterCriticalSection(Lock);
  try
    Entry:=FindEntry(Name); if Entry=nil then Exit;
    if (Temporary<>nil) and (Temporary.IndexOf(Name)>=0) then Exit(Fallback+Name);
    if ValidFont(Entry,Directory+Name) or Extract(Directory) then Exit(Directory+Name);
    { A read-only profile can still use the embedded outlines. }
    if Fallback='' then begin
      CreateGUID(ID); Path:=IncludeTrailingPathDelimiter(GetTempDir(False))+'pastex-fonts-'+GUIDToString(ID);
      if not CreateDir(Path) then Exit;
      Temporary:=TStringList.Create; Temporary.Sorted:=True; Fallback:=IncludeTrailingPathDelimiter(Path);
    end;
    if Extract(Fallback) then begin Temporary.Add(Name); Result:=Fallback+Name; end;
  finally LeaveCriticalSection(Lock); end;
end;
procedure CloseFonts;
var I:Integer;
begin
  if Fallback<>'' then begin
    for I:=0 to Temporary.Count-1 do DeleteFile(Fallback+Temporary[I]);
    RemoveDir(ExcludeTrailingPathDelimiter(Fallback));
  end;
  Names.Free; Archive.Free; Temporary.Free; DoneCriticalSection(Lock);
end;
initialization InitCriticalSection(Lock);
finalization CloseFonts;
{$ENDIF}
end.
