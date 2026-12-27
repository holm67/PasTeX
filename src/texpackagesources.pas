unit TeXPackageSources;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
function LocalTeXSource(const Name,Directory:string):string;
function ResolveTeXSource(const Name,Directory:string):string;
function ReadTeXSource(const Path:string; Refresh:Boolean=False; Retain:Boolean=True):string;
implementation
uses Classes, SysUtils, TeXFileSearch, SourceBuffers;
const CacheLimit=4*1024*1024; FileLimit=1024*1024; PathLimit=256;
type TSourceEntry=class
  Text,Stamp:string;
end;
var Paths,Files:TStringList; CacheSize:Integer;
function LocalTeXSource(const Name,Directory:string):string;
begin
  if Name='' then Exit('');
  if (Directory='') or (ExtractFileDrive(Name)<>'') or (Name[1] in ['/','\']) then Result:=Name
  else Result:=IncludeTrailingPathDelimiter(Directory)+Name;
  if FileExists(Result) then Result:=ExpandFileName(Result) else Result:='';
end;
function ResolveTeXSource(const Name,Directory:string):string;
var Key:string; I:Integer; Entry:TSourceEntry;
begin
  Result:=LocalTeXSource(Name,Directory);
  if (Result<>'') or (Trim(Name)='') then Exit;
  { TeX's kpathsea search respects TEXINPUTS and the active installation;
    local files keep precedence, including newly created package files. }
  Key:=Directory+'|'+Name; I:=Paths.IndexOf(Key);
  if I>=0 then Exit(TSourceEntry(Paths.Objects[I]).Text);
  Result:=SearchTeXFile(Name);
  if Paths.Count>=PathLimit then Paths.Delete(0);
  Entry:=TSourceEntry.Create; Entry.Text:=Result; Paths.AddObject(Key,Entry);
end;
function ReadTeXSource(const Path:string; Refresh:Boolean; Retain:Boolean):string;
var Entry:TSourceEntry; Stamp:string; I:Integer;
begin
  Result:=''; Stamp:=PreviewFileStamp(Path); if Stamp='' then Exit;
  I:=Files.IndexOf(Path);
  if I>=0 then begin
    Entry:=TSourceEntry(Files.Objects[I]);
    if not Refresh and (Entry.Stamp=Stamp) then Exit(Entry.Text);
    Dec(CacheSize,Length(Entry.Text)); Files.Delete(I);
  end;
  try Result:=ReadTeXSourceFile(Path,FileLimit);
  except on E:EStreamError do Exit(''); end;
  if Copy(Result,1,3)=#$EF#$BB#$BF then Delete(Result,1,3);
  if Result='' then Exit;
  {$IFDEF UNIX}if Pos(#13,Result)>0 then{$ENDIF}
    Result:=AdjustLineBreaks(Result);
  if Result[Length(Result)]<>#10 then Result:=Result+LineEnding;
  if not Retain then Exit;
  while (CacheSize+Length(Result)>CacheLimit) and (Files.Count>0) do begin
    Entry:=TSourceEntry(Files.Objects[0]); Dec(CacheSize,Length(Entry.Text)); Files.Delete(0);
  end;
  Entry:=TSourceEntry.Create; Entry.Text:=Result; Entry.Stamp:=Stamp;
  Files.AddObject(Path,Entry); Inc(CacheSize,Length(Result));
end;
initialization
  Paths:=TStringList.Create; Paths.CaseSensitive:=True; Paths.UseLocale:=False; Paths.Sorted:=True; Paths.OwnsObjects:=True;
  Files:=TStringList.Create; Files.CaseSensitive:=True; Files.UseLocale:=False; Files.OwnsObjects:=True;
finalization
  Files.Free; Paths.Free;
end.
