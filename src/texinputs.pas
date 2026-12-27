unit TeXInputs;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$modeswitch advancedrecords}
interface
uses SysUtils;
type
  TInputExists=function(const FileName:string):Boolean of object;
  TTeXInputSpec=record
    Command,Directory,Name:string;
    First,After,DirectoryFirst,DirectoryAfter:Integer;
    function Target:string;
    function WithTarget(const Text,FileName:string; const BaseDirectory:string=''):string;
    function Resolve(const Parent:string; const Folders:TStringArray;
      out Nested:TStringArray; Exists:TInputExists=nil):string;
  end;
function IsTeXImportCommand(const Name:string):Boolean;
function IsTeXInputCommand(const Name:string):Boolean;
function ReadTeXInput(const Text,Command:string; var P:Integer):TTeXInputSpec;
function RelativeTeXPath(const Directory,FileName:string):string;
function InputPath(const Name,Folder:string; Exists:TInputExists=nil):string;
function GraphicPath(const Name,Folder,Context:string; PDFOnly:Boolean=False):string;
implementation
uses TeXMacros, SourceRanges;
function IsTeXImportCommand(const Name:string):Boolean;
begin
  case Name of
    'import','inputfrom','includefrom','subimport','subinputfrom','subincludefrom':Result:=True;
    else Result:=False;
  end;
end;
function IsTeXInputCommand(const Name:string):Boolean;
begin
  Result:=(Name='input') or (Name='include') or (Name='subfile') or
    (Name='subfileinclude') or IsTeXImportCommand(Name);
end;
function ReadTeXInput(const Text,Command:string; var P:Integer):TTeXInputSpec;
var Closed:Boolean;
begin
  Result:=Default(TTeXInputSpec); Result.Command:=Command;
  SkipTeXSpace(Text,P);
  if IsTeXImportCommand(Command) then begin
    if Copy(Text,P,1)='*' then Inc(P);
    Result.Directory:=ReadTeXGroup(Text,P,'{','}',False,@Closed);
    if not Closed then Exit;
    Result.DirectoryAfter:=P-2;
    Result.DirectoryFirst:=P-2-Length(Result.Directory);
    Result.Directory:=Trim(Result.Directory);
    SkipTeXSpace(Text,P);
  end;
  Result.First:=P-1;
  if Copy(Text,P,1)='{' then begin
    Inc(Result.First);
    ReadTeXGroup(Text,P,'{','}',False,@Closed);
    if not Closed then Exit;
    Result.After:=P-2;
  end else if Command='input' then begin
    if Copy(Text,P,1)='"' then begin
      Inc(P);
      while (P<=Length(Text)) and not (Text[P] in ['"',#10,#13]) do Inc(P);
      if Copy(Text,P,1)<>'"' then Exit;
      Inc(P);
    end else
      while (P<=Length(Text)) and not (Text[P] in [' ',#9,#10,#13,'%','\','{','}']) do Inc(P);
    Result.After:=P-1;
  end else Exit;
  while (Result.First<Result.After) and (Text[Result.First+1] in [#1..#32]) do Inc(Result.First);
  while (Result.After>Result.First) and (Text[Result.After] in [#1..#32]) do Dec(Result.After);
  if (Result.After-Result.First>=2) and (Text[Result.First+1]='"') and (Text[Result.After]='"') then begin
    Inc(Result.First); Dec(Result.After);
  end;
  Result.Name:=Copy(Text,Result.First+1,Result.After-Result.First);
end;
function TTeXInputSpec.Target:string;
begin
  Result:=Name;
  if (Directory='') or (Name='') then Exit;
  if Directory[Length(Directory)]<>'/' then Result:='/'+Result;
  Result:=Directory+Result;
end;
function RelativeTeXPath(const Directory,FileName:string):string;
begin
  if Directory='' then Result:=FileName
  else Result:=ExtractRelativePath(IncludeTrailingPathDelimiter(Directory),FileName);
  {$IFDEF MSWINDOWS}Result:=StringReplace(Result,'\','/',[rfReplaceAll]);{$ENDIF}
end;
function TTeXInputSpec.WithTarget(const Text,FileName:string; const BaseDirectory:string):string;
var FilePart,Folder:string;
begin
  FilePart:=RelativeTeXPath(BaseDirectory,FileName);
  if IsTeXImportCommand(Command) then begin
    Folder:=ExtractFilePath(FilePart);
    if Folder='' then Folder:='./';
    FilePart:=ExtractFileName(FilePart);
  end;
  if (After<First) or (After=0) then begin
    Result:='\'+Command;
    if IsTeXImportCommand(Command) then Result:=Result+'{'+Folder+'}';
    Exit(Result+'{'+FilePart+'}');
  end;
  if (Command='input') and (After=Length(Text)) then FilePart:='{'+FilePart+'}';
  Result:=ReplaceSourceRange(Text,First,After,FilePart);
  if DirectoryAfter>0 then Result:=ReplaceSourceRange(Result,DirectoryFirst,DirectoryAfter,Folder);
end;
function Absolute(const Name:string):Boolean;
begin Result:=(ExtractFileDrive(Name)<>'') or ((Name<>'') and (Name[1] in ['/','\'])); end;
function DocumentPath(const Name,Folder:string):string;
begin
  if (Folder='') or Absolute(Name) then Result:=ExpandFileName(Name)
  else Result:=ExpandFileName(IncludeTrailingPathDelimiter(Folder)+Name);
end;
function GraphicPath(const Name,Folder,Context:string; PDFOnly:Boolean):string;
var Paths,Extensions,Command,Base,Ext:string; P:Integer;
  function Locate(const FileName:string):string;
  var Prefix:string; I:Integer;
  begin
    Result:=DocumentPath(FileName,Folder);
    if FileExists(Result) then Exit;
    if not Absolute(FileName) then begin
      I:=1; SkipTeXSpace(Paths,I);
      while (I<=Length(Paths)) and (Paths[I]='{') do begin
        Prefix:=Trim(ReadTeXGroup(Paths,I,'{','}'));
        Result:=DocumentPath(Prefix+FileName,Folder);
        if FileExists(Result) then Exit;
        SkipTeXSpace(Paths,I);
      end;
    end;
    Result:='';
  end;
begin
  Result:=''; Base:=Trim(Name);
  if (Base='') or (Pos(#0,Base)>0) then Exit;
  if (Length(Base)>=2) and (Base[1]='"') and (Base[Length(Base)]='"') then
    Base:=Copy(Base,2,Length(Base)-2);
  Paths:=''; Extensions:='.pdf,.png,.jpg,.jpeg,.bmp';
  if (Pos('\graphicspath',Context)>0) or (Pos('\DeclareGraphicsExtensions',Context)>0) then begin
    P:=1;
    while NextTeXCommand(Context,P,Command) do
      case Command of
        'graphicspath':Paths:=StripTeXComments(ReadTeXGroup(Context,P,'{','}'));
        'DeclareGraphicsExtensions':Extensions:=StripTeXComments(ReadTeXGroup(Context,P,'{','}'));
      end;
  end;
  { graphicx tries one extension across all search directories before
    trying the next. A dot can also be part of the file's base name. }
  if ExtractFileExt(Base)<>'' then begin
    Result:=Locate(Base);
    if (Result<>'') or PDFOnly then Exit;
  end;
  if PDFOnly then Exit(Locate(Base+'.pdf'));
  for Ext in Extensions.Split([',']) do begin
    Result:=Locate(Base+Trim(Ext));
    if Result<>'' then Exit;
  end;
end;
function Available(const Path:string; Exists:TInputExists):Boolean;
begin Result:=(Path<>'') and (FileExists(Path) or (Assigned(Exists) and Exists(Path))); end;
function InputPath(const Name,Folder:string; Exists:TInputExists):string;
var Value:string;
begin
  Result:=''; Value:=Trim(Name); if Value='' then Exit;
  if (Pos('\',Value)>0) or (Pos('#',Value)>0) or (Pos('$',Value)>0) then Exit;
  if (Pos(#0,Value)>0) or (Pos(#10,Value)>0) or (Pos(#13,Value)>0) then Exit;
  if ExtractFileExt(Value)='' then Value:=Value+'.tex';
  Result:=DocumentPath(Value,Folder);
  if (ExtractFileExt(Value)<>'.tex') and not Available(Result,Exists) and Available(Result+'.tex',Exists) then Result:=Result+'.tex';
end;
function TTeXInputSpec.Resolve(const Parent:string; const Folders:TStringArray;
  out Nested:TStringArray; Exists:TInputExists):string;
var I:Integer; Base,Path,Folder:string;
begin
  Result:=''; Nested:=Folders;
  if Name='' then Exit;
  if Nested=nil then Nested:=TStringArray.Create(Parent);
  if IsTeXImportCommand(Command) or (Command='subfile') or (Command='subfileinclude') then begin
    { import starts at the master. subimport and subfiles extend the
      enclosing import, including through intermediate input files. }
    if Copy(Command,1,3)='sub' then Base:=Nested[High(Nested)] else Base:=Nested[0];
    Result:=InputPath(Target,Base,Exists); if Result='' then Exit;
    if IsTeXImportCommand(Command) then begin
      Folder:=Directory;
      if not Absolute(Folder) then Folder:=IncludeTrailingPathDelimiter(Base)+Folder;
      Folder:=ExpandFileName(Folder);
    end else Folder:=ExtractFileDir(Result);
    SetLength(Nested,Length(Nested)+1); Nested[High(Nested)]:=Folder;
    Exit;
  end;
  if Length(Nested)>1 then Base:=Nested[High(Nested)] else Base:=Parent;
  Result:=InputPath(Name,Base,Exists);
  if (Result='') or Absolute(Name) or ((Length(Nested)=1) and (Parent=Nested[0])) or Available(Result,Exists) then Exit;
  for I:=High(Nested) downto 0 do begin
    if Nested[I]=Base then Continue;
    Path:=InputPath(Name,Nested[I],Exists);
    if Available(Path,Exists) then Exit(Path);
  end;
end;
end.
