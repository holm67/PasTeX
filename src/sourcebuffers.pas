unit SourceBuffers;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils;
type
  TSourceBuffer=class
    Text:string;
    Revision:QWord;
  end;
  { Keep paths separate from their text: reading a buffer shares the string
    instead of allocating a copy of a name=value entry on every lookup. }
  TSourceBuffers=class
  private
    FItems:TStringList;
    function GetCount:Integer;
    function GetName(Index:Integer):string;
    function GetText(Index:Integer):string;
    function GetValue(const Path:string):string;
    procedure SetValue(const Path,Text:string);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Delete(Index:Integer);
    procedure Assign(Other:TSourceBuffers);
    function IndexOf(const Path:string):Integer;
    function Buffer(Index:Integer):TSourceBuffer;
    property Count:Integer read GetCount;
    property Names[Index:Integer]:string read GetName;
    property ValueFromIndex[Index:Integer]:string read GetText;
    property Values[const Path:string]:string read GetValue write SetValue; default;
  end;
function ReadTeXSourceFile(const Path:string; Limit:SizeInt=0; Share:Word=fmShareDenyNone):string;
function TryFileCRC32(const Path:string; Size:Int64; out Sum:Cardinal):Boolean;
function PreviewFileStamp(const Path:string; CheckContent:Boolean=False):string;
implementation
uses PasZLib{$IFDEF LINUX}, BaseUnix{$ENDIF};

function TryFileCRC32(const Path:string; Size:Int64; out Sum:Cardinal):Boolean;
var Stream:TFileStream; Buffer:array[0..8191] of Byte; Count:Integer;
begin
  Result:=False; Sum:=0;
  try
    Stream:=TFileStream.Create(Path,fmOpenRead or fmShareDenyNone);
    try
      if Stream.Size<>Size then Exit;
      while Size>0 do begin
        Count:=SizeOf(Buffer); if Size<Count then Count:=Size;
        Stream.ReadBuffer(Buffer,Count); Dec(Size,Count);
        Sum:=crc32(Sum,@Buffer,Count);
      end;
      Result:=Stream.Position=Stream.Size;
    finally Stream.Free; end;
  except on E:EStreamError do Exit; end;
end;

function PreviewFileStamp(const Path:string; CheckContent:Boolean):string;
var Bytes:Int64; Sum:Cardinal;
    {$IFDEF LINUX}Info:Stat;{$ELSE}Info:TSearchRec;{$ENDIF}
begin
  Result:=''; if (Path='') or (Pos(#0,Path)>0) then Exit;
  { Keep subsecond changes and file replacements visible to every preview
    cache, including a save that preserves the length of the document. }
  {$IFDEF LINUX}
  if (fpStat(Path,Info)<>0) or not fpS_ISREG(Info.st_mode) then Exit;
  Bytes:=Info.st_size;
  Result:=IntToStr(Info.st_dev)+':'+IntToStr(Info.st_ino)+':'+
    IntToStr(Info.st_mtime)+':'+IntToStr(Info.st_mtime_nsec)+':'+
    IntToStr(Info.st_ctime)+':'+IntToStr(Info.st_ctime_nsec);
  {$ELSE}
  if FindFirst(Path,faAnyFile,Info)<>0 then Exit;
  try
    if (Info.Attr and faDirectory)<>0 then Exit;
    Bytes:=Info.Size;
    {$IFDEF MSWINDOWS}
    with Info.FindData.ftLastWriteTime do
      Result:=IntToStr(dwHighDateTime)+':'+IntToStr(dwLowDateTime);
    {$ELSE}
    Result:=IntToStr(DateTimeToFileDate(Info.TimeStamp));
    {$ENDIF}
  finally FindClose(Info); end;
  {$ENDIF}
  Result:=Result+':'+IntToStr(Bytes);
  { Verify small local package and plot inputs on coarse filesystems. }
  if CheckContent and (Bytes<=1024*1024) then begin
    if not TryFileCRC32(Path,Bytes,Sum) then Exit('');
    Result:=Result+':'+IntToStr(Sum);
  end;
end;
function ReadTeXSourceFile(const Path:string; Limit:SizeInt; Share:Word):string;
var Stream:TFileStream; Bytes:Int64;
begin
  Stream:=TFileStream.Create(Path,fmOpenRead or Share);
  try
    Bytes:=Stream.Size;
    if (Limit>0) and (Bytes>Limit) then raise EReadError.Create('File exceeds the preview size limit: '+Path);
    if Bytes>High(Integer) then raise EReadError.Create('Source file exceeds the editor size limit: '+Path);
    SetLength(Result,Bytes); if Bytes>0 then Stream.ReadBuffer(Result[1],Bytes);
  finally Stream.Free; end;
  if Pos(#0,Result)>0 then raise EReadError.Create('The file contains null bytes. Open a UTF-8 text file: '+Path);
end;
constructor TSourceBuffers.Create;
begin
  inherited Create; FItems:=TStringList.Create; FItems.OwnsObjects:=True;
  FItems.CaseSensitive:={$IFDEF UNIX}True{$ELSE}False{$ENDIF}; FItems.Sorted:=True;
end;
destructor TSourceBuffers.Destroy;
begin FItems.Free; inherited; end;
procedure TSourceBuffers.Clear;
begin FItems.Clear; end;
procedure TSourceBuffers.Delete(Index:Integer);
begin FItems.Delete(Index); end;
procedure TSourceBuffers.Assign(Other:TSourceBuffers);
var I:Integer;
begin
  if Other=Self then Exit;
  Clear; for I:=0 to Other.Count-1 do Values[Other.Names[I]]:=Other.ValueFromIndex[I];
end;
function TSourceBuffers.GetCount:Integer;
begin Result:=FItems.Count; end;
function TSourceBuffers.GetName(Index:Integer):string;
begin Result:=FItems[Index]; end;
function TSourceBuffers.IndexOf(const Path:string):Integer;
begin Result:=FItems.IndexOf(Path); end;
function TSourceBuffers.Buffer(Index:Integer):TSourceBuffer;
begin Result:=TSourceBuffer(FItems.Objects[Index]); end;
function TSourceBuffers.GetText(Index:Integer):string;
begin Result:=Buffer(Index).Text; end;
function TSourceBuffers.GetValue(const Path:string):string;
var I:Integer;
begin I:=IndexOf(Path); if I<0 then Result:='' else Result:=GetText(I); end;
procedure TSourceBuffers.SetValue(const Path,Text:string);
var I:Integer; Item:TSourceBuffer;
begin
  I:=IndexOf(Path);
  if I<0 then begin Item:=TSourceBuffer.Create; FItems.AddObject(Path,Item); end
  else Item:=Buffer(I);
  if Item.Text=Text then Exit;
  Item.Text:=Text; Inc(Item.Revision);
end;
end.
