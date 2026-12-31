unit TeXProject;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses TeXInputs, Classes, SysUtils, SourceBuffers;
const MaxProjectBytes=8*1024*1024;
type
  TTeXInput=record
    First,After:Integer;
    Command,Path:string;
    Folders:TStringArray;
    Included,ClearPage,Subfile:Boolean;
  end;
  TTeXInputs=array of TTeXInput;
  { Keep byte ranges until the expanded size is known, then allocate once. }
  TProjectText=class
  private
    FParts:array of record Text:string; First,After:Integer; end;
    FCount:Integer;
    FLineBreak,FClearPage:string;
  public
    Position:Integer;
    constructor Create(const Master:string='');
    procedure Append(const Value:string; First:Integer=0; After:Integer=MaxInt);
    function BeginInput(PageBreak,LeadingSpace:Boolean):Integer;
    procedure EndInput(BodyFirst:Integer; PageBreak,FollowingLine:Boolean);
    function Finish(const Existing:string=''):string;
  end;
  TTeXProject=class
  private
    FOverrides,FCache:TSourceBuffers;
    FStack:TStringList;
    FIncludeOnly,FEngine:string;
    FShortVerbs:TSysCharSet;
    FBytes:SizeInt;
    FChildPath:string;
    FChildFirst,FChildAfter:Integer;
    procedure Expand(const Text,Path:string; Output:TProjectText; Links:TStrings; FollowingLine:Boolean=False; const Folders:TStringArray=nil);
  public
    Warning:string;
    constructor Create;
    destructor Destroy; override;
    procedure SetSource(const Path,Text:string);
    function HasBuffer(const Path:string):Boolean;
    function TryReadSource(const Path:string; out Value:string; Original:PAnsiString=nil):Boolean;
    function ReadSource(const Path:string):string;
    function Expanded(const Text,Path:string; const Preamble:string=''):string;
    procedure ParentContext(const Root,Child:string; var Preamble:string; out Before,After:string);
    procedure LinkedFiles(const Text,Path:string; Dest:TStrings);
    class function RootFile(const Text,Path:string):string; static;
    property Engine:string read FEngine write FEngine;
  end;
function ResolveTeXInput(const Name,ParentPath:string):string;
function TeXDirective(const Text,Key:string):string;
function MayHaveInputs(const Source:string):Boolean;
function HasBodyInputs(const Source,Preamble:string):Boolean;
function DocumentInputs(const Text,Path,Preamble:string; const Engine:string='pdflatex';
  const Folders:TStringArray=nil; Exists:TInputExists=nil):TTeXInputs;
function InputEndsLine(const Text:string; After,Limit:Integer; FollowingLine:Boolean):Boolean;
function InputBodyEnd(const Text:string; After:Integer; FollowingLine:Boolean):Integer;
{ Offset is a zero-based byte position in the containing file's source. }
function LinkedTeXInputAt(const Text,ParentPath:string; Offset:Integer):string;
function LinkedTeXInputRange(const Text:string; Offset:Integer; out First,Last:Integer):Boolean;
function TeXHyperlinkAt(const Text:string; Offset:Integer; out Target:string; out First,Last:Integer):Boolean;
function TeXHyperlinkDestination(const Text,Target:string):Integer;
implementation
uses Math, StrUtils, TeXMacros, TeXBibliography, TeXDocument, TeXDocumentMetrics, SourceRanges;
constructor TProjectText.Create(const Master:string);
begin
  inherited Create;
  { Generated boundaries must occupy the same bytes in the source and page views. }
  FLineBreak:=SourceLineBreak(Master);
  FClearPage:='\clearpage'+FLineBreak;
end;
procedure TProjectText.Append(const Value:string; First,After:Integer);
begin
  After:=Min(After,Length(Value));
  if After<=First then Exit;
  if FCount=Length(FParts) then SetLength(FParts,2*FCount+16);
  FParts[FCount].Text:=Value; FParts[FCount].First:=First; FParts[FCount].After:=After;
  Inc(FCount); Inc(Position,After-First);
end;
function TProjectText.BeginInput(PageBreak,LeadingSpace:Boolean):Integer;
begin
  if PageBreak then Append(FClearPage) else if LeadingSpace then Append(' ');
  Result:=Position;
end;
function InputEndsLine(const Text:string; After,Limit:Integer; FollowingLine:Boolean):Boolean;
begin
  while (After<Limit) and (Text[After+1] in [' ',#9]) do Inc(After);
  if After>=Limit then Exit(FollowingLine);
  Result:=Text[After+1] in [#10,#13];
end;
function InputBodyEnd(const Text:string; After:Integer; FollowingLine:Boolean):Integer;
begin
  { A single end of line in each file still represents one interword space. }
  Result:=After;
  if FollowingLine and (After>0) and (Text[After] in [#10,#13]) then begin
    Dec(Result); if (Text[After]=#10) and (Result>0) and (Text[Result]=#13) then Dec(Result);
  end;
end;
procedure TProjectText.EndInput(BodyFirst:Integer; PageBreak,FollowingLine:Boolean);
begin
  if not FollowingLine and (Position>BodyFirst) then with FParts[FCount-1] do
    if not (Text[After] in [#10,#13]) then Append(FLineBreak);
  if PageBreak then Append(FClearPage);
end;
function TProjectText.Finish(const Existing:string):string;
var I,P:Integer;
begin
  if (FCount=1) and (Length(FParts[0].Text)=Position) then Exit(FParts[0].Text);
  if Length(Existing)=Position then begin
    P:=1;
    for I:=0 to FCount-1 do with FParts[I] do begin
      if not CompareMem(@Existing[P],@Text[First+1],After-First) then Break;
      Inc(P,After-First);
    end;
    if P>Position then Exit(Existing);
  end;
  SetLength(Result,Position); P:=1;
  for I:=0 to FCount-1 do with FParts[I] do begin
    Move(Text[First+1],Result[P],After-First); Inc(P,After-First);
  end;
end;
function MayHaveInputs(const Source:string):Boolean;
var P,Delta:SizeInt; Q:Integer; Cmd:string;
begin
  Result:=False; P:=1;
  while P<=Length(Source)-5 do begin
    Delta:=IndexByte(Source[P],Length(Source)-P-4,Ord('\'));
    if Delta<0 then Exit;
    Inc(P,Delta+1);
    { The input families start with inp, inc, imp or sub. }
    case Source[P] of
      'i':if not (Source[P+2] in ['p','c']) then Continue;
      's':if Source[P+2]<>'b' then Continue;
      else Continue;
    end;
    Q:=P-1; Cmd:=ReadTeXCommand(Source,Q);
    if (Cmd='includeonly') or IsTeXInputCommand(Cmd) then Exit(True);
    P:=Q;
  end;
end;
function NextInput(const Text:string; var P:Integer; var Only:string; Collect:Boolean;
  out First:Integer; out Spec:TTeXInputSpec; const ShortVerbs:TSysCharSet=[]):Boolean;
var Depth:Integer; Command:string;
begin
  Result:=False; Depth:=0;
  while P<=Length(Text) do begin
    if (Text[P] in ShortVerbs) and SkipShortVerb(Text,P) then Continue;
    if Text[P]='%' then begin P:=TeXLineEnd(Text,P); Continue; end;
    if Text[P]='{' then Inc(Depth) else if Text[P]='}' then Depth:=Max(0,Depth-1);
    if Text[P]<>'\' then begin Inc(P); Continue; end;
    First:=P-1;
    if not ReadVisibleCommand(Text,P,Command) or SkipURLTarget(Text,Command,P) or (Depth<>0) then Continue;
    if Command='end' then begin
      if ReadTeXGroup(Text,P,'{','}')='document' then Exit;
      Continue;
    end;
    if Command='includeonly' then begin
      Only:=','+StringReplace(ReadTeXGroup(Text,P,'{','}'),' ','',[rfReplaceAll])+','; Continue;
    end;
    if Collect and IsTeXInputCommand(Command) then begin
      Spec:=ReadTeXInput(Text,Command,P); Exit(True);
    end;
  end;
end;
function HasBodyInputs(const Source,Preamble:string):Boolean;
var P,A:Integer; Only:string; Spec:TTeXInputSpec;
begin
  { Opening a master needs only the first live input. Resolve paths once
    when the project collects its linked files. }
  if not MayHaveInputs(Source) then Exit(False);
  P:=Length(Preamble)+1; Only:='';
  Result:=NextInput(Source,P,Only,True,A,Spec,ShortVerbDelimiters(Preamble));
end;
function ScanInputs(const Source,Path:string; var Only:string; Collect:Boolean; const Engine:string;
  const Folders:TStringArray=nil; Exists:TInputExists=nil; const ShortVerbs:TSysCharSet=[]):TTeXInputs;
var P,A,N:Integer; Spec:TTeXInputSpec; Name,Text,Parent:string; Search:TStringArray;
begin
  if Collect then begin if not MayHaveInputs(Source) then Exit(nil); end
  else if Pos('\includeonly',Source)=0 then Exit(nil);
  Text:=Source; if Engine<>'' then Text:=ActiveTeXSource(Source,Engine,ShortVerbs);
  Result:=nil; P:=1; N:=0; Parent:=ExtractFileDir(ExpandFileName(Path));
  Search:=Folders; if Collect and (Search=nil) then Search:=TStringArray.Create(Parent);
  while NextInput(Text,P,Only,Collect,A,Spec,ShortVerbs) do begin
    if N=Length(Result) then SetLength(Result,Max(4,N*2));
    Result[N].First:=A; Result[N].After:=P-1; Result[N].Command:=Spec.Command;
    Result[N].Path:=Spec.Resolve(Parent,Search,Result[N].Folders,Exists);
    Result[N].ClearPage:=(Spec.Command='include') or (Spec.Command='subfileinclude') or
      (Spec.Command='includefrom') or (Spec.Command='subincludefrom');
    Result[N].Subfile:=(Spec.Command='subfile') or (Spec.Command='subfileinclude');
    Result[N].Included:=True;
    if Result[N].ClearPage and (Only<>'') then begin
      Name:=Spec.Target;
      if ((Length(Folders)>1) and (Copy(Spec.Command,1,3)='sub')) and (Result[N].Path<>'') then
        Name:=RelativeTeXPath(Folders[0],Result[N].Path);
      Result[N].Included:=(Pos(','+Name+',',Only)>0) or (Pos(','+ChangeFileExt(Name,'')+',',Only)>0);
    end;
    Inc(N);
  end;
  SetLength(Result,N);
end;
function DocumentInputs(const Text,Path,Preamble:string; const Engine:string;
  const Folders:TStringArray; Exists:TInputExists):TTeXInputs;
var Only:string;
begin
  Only:=''; ScanInputs(Preamble,'',Only,False,Engine);
  Result:=ScanInputs(Text,Path,Only,True,Engine,Folders,Exists,ShortVerbDelimiters(Preamble));
end;
function InputLink(const Text:string; Offset:Integer; out Name:string; out First,Last:Integer):Boolean;
var P,A:Integer; Only:string; Spec:TTeXInputSpec;
begin
  Result:=False; Name:=''; First:=-1; Last:=-1; P:=1; Only:='';
  if (Offset<0) or (Offset>Length(Text)) then Exit;
  while NextInput(Text,P,Only,True,A,Spec) do begin
    if A>Offset then Exit;
    if (Offset<=P-1) and (Spec.Name<>'') then begin
      Name:=Spec.Target; First:=Spec.First; Last:=Spec.After;
      Exit(ResolveTeXInput(Name,'')<>'');
    end;
  end;
end;
function LinkedTeXInputRange(const Text:string; Offset:Integer; out First,Last:Integer):Boolean;
var Name:string;
begin Result:=InputLink(Text,Offset,Name,First,Last); end;
function LinkedTeXInputAt(const Text,ParentPath:string; Offset:Integer):string;
var First,Last:Integer; Name:string;
begin
  Result:=''; if InputLink(Text,Offset,Name,First,Last) then Result:=ResolveTeXInput(Name,ParentPath);
end;
function TeXHyperlinkAt(const Text:string; Offset:Integer; out Target:string; out First,Last:Integer):Boolean;
var P,A,Q:Integer; Command,Key:string;
begin
  Result:=False; Target:=''; First:=-1; Last:=-1; P:=1;
  while NextTeXCommand(Text,P,Command,@A) do begin
    if A-1>Offset then Break;
    if Command='nolinkurl' then begin SkipURLTarget(Text,Command,P); Continue; end;
    if (Command<>'href') and (Command<>'url') and (Command<>'hyperref') and (Command<>'hyperlink') then Continue;
    Target:='';
    if Command='href' then ReadTeXGroup(Text,P,'[',']');
    if Command='hyperref' then begin
      SkipTeXSpace(Text,P); if Copy(Text,P,1)<>'[' then Continue;
      Key:=ReadTeXGroup(Text,P,'[',']'); Target:='label:'+Key;
    end else begin
      SkipTeXSpace(Text,P); Q:=P+1; Key:=ReadTeXGroup(Text,P,'{','}',True);
      if Command='hyperlink' then Target:='anchor:'+Key else Target:='url:'+Key;
      if Command='url' then begin First:=Q-1; Last:=First+Length(Key); end;
    end;
    if Command<>'url' then begin
      SkipTeXSpace(Text,P); First:=P; Key:=ReadTeXGroup(Text,P,'{','}'); Last:=First+Length(Key);
    end;
    if (Offset>=A-1) and (Offset<=P-1) then Exit(Target<>'');
    First:=-1; Last:=-1; Target:='';
  end;
end;
function TeXHyperlinkDestination(const Text,Target:string):Integer;
var P,A:Integer; Command,Key,Expected:string;
begin
  Result:=-1; P:=1; Expected:='label'; Key:=Copy(Target,7,MaxInt);
  if Copy(Target,1,7)='anchor:' then begin Expected:='hypertarget'; Key:=Copy(Target,8,MaxInt); end;
  while NextTeXCommand(Text,P,Command,@A) do begin
    if SkipURLTarget(Text,Command,P) then Continue;
    if Command<>Expected then Continue;
    if Command='label' then begin
      if ReadLabelKey(Text,P)=Key then Exit(A-1);
    end else if ReadTeXGroup(Text,P,'{','}')=Key then Exit(A-1);
  end;
end;
function ResolveTeXInput(const Name,ParentPath:string):string;
begin Result:=InputPath(Name,ExtractFileDir(ParentPath)); end;
constructor TTeXProject.Create;
begin
  inherited Create; FEngine:='pdflatex'; FOverrides:=TSourceBuffers.Create; FCache:=TSourceBuffers.Create; FStack:=TStringList.Create;
  {$IFDEF UNIX}
  FStack.CaseSensitive:=True;
  {$ENDIF}
end;
destructor TTeXProject.Destroy;
begin FStack.Free; FCache.Free; FOverrides.Free; inherited Destroy; end;
function TTeXProject.HasBuffer(const Path:string):Boolean;
begin Result:=FOverrides.IndexOf(Path)>=0; end;
procedure TTeXProject.SetSource(const Path,Text:string);
begin
  if Path<>'' then FOverrides[ExpandFileName(Path)]:=Text;
end;
function TTeXProject.TryReadSource(const Path:string; out Value:string; Original:PAnsiString):Boolean;
var I,CacheIndex:Integer; Key,Disk:string;
begin
  Key:=ExpandFileName(Path); I:=FOverrides.IndexOf(Key); Value:='';
  if (I<0) or (Original<>nil) then begin
    CacheIndex:=FCache.IndexOf(Key);
    if CacheIndex>=0 then Disk:=FCache.ValueFromIndex[CacheIndex]
    else if FileExists(Key) then begin
      try Disk:=ReadTeXSourceFile(Key,MaxProjectBytes);
      except on E:EStreamError do begin Warning:=E.Message; Exit(False); end; end;
      FCache[Key]:=Disk;
    end else if I<0 then begin Warning:='Cannot read subfile: '+Key; Exit(False); end;
  end;
  if I>=0 then Value:=FOverrides.ValueFromIndex[I] else Value:=Disk;
  if Original<>nil then Original^:=Disk;
  Result:=True;
end;
function TTeXProject.ReadSource(const Path:string):string;
begin
  TryReadSource(Path,Result);
end;
procedure TTeXProject.Expand(const Text,Path:string; Output:TProjectText; Links:TStrings; FollowingLine:Boolean; const Folders:TStringArray);
var Start,BodyFirst,Limit:Integer; Value:string; Document:TTeXDocument; Inputs:TTeXInputs; Link:TTeXInput; NextLine:Boolean;
begin
  Start:=0; Limit:=InputBodyEnd(Text,Length(Text),FollowingLine);
  if FStack.Count>33 then Warning:='Subfile nesting exceeds 32 levels.'
  else begin
    if Links=nil then Inputs:=ScanInputs(Text,Path,FIncludeOnly,True,FEngine,Folders,@HasBuffer,FShortVerbs)
    else Inputs:=ScanInputs(Text,Path,FIncludeOnly,True,'',Folders,@HasBuffer,FShortVerbs);
  end;
  for Link in Inputs do begin
    if Link.Path='' then Continue;
    if Links<>nil then begin
      if Links.IndexOf(Link.Path)<0 then Links.Add(Link.Path);
    end else if not Link.Included then begin
      Output.Append(Text,Start,Link.First);
      if Link.ClearPage then Output.Append(Output.FClearPage);
      Start:=Link.After; Continue;
    end;
    if FStack.IndexOf(Link.Path)>=0 then begin Warning:='Recursive subfile: '+Link.Path; Continue; end;
    if not TryReadSource(Link.Path,Value) then Continue;
    Inc(FBytes,Length(Value)); if FBytes>MaxProjectBytes then begin Warning:='Expanded preview exceeds 8 MiB.'; Break; end;
    if Link.Subfile then begin
      Document:=TTeXDocument.Create;
      try
        Document.Parse(Value);
        if Document.Preamble<>'' then Value:=Document.SourceWith('','');
      finally Document.Free; end;
    end;
    if Output<>nil then begin
      Output.Append(Text,Start,Link.First);
      BodyFirst:=Output.BeginInput(Link.ClearPage,EndsTeXControlWord(Text,Link.First));
    end;
    FStack.Add(Link.Path);
    NextLine:=not Link.ClearPage and InputEndsLine(Text,Link.After,Limit,FollowingLine);
    try Expand(Value,Link.Path,Output,Links,NextLine,Link.Folders); finally FStack.Delete(FStack.Count-1); end;
    if Output<>nil then begin
      { File identity disambiguates repeated text and empty chapters. }
      if (FChildPath<>'') and (FChildFirst<0) and (Link.Path=FChildPath) then begin
        FChildFirst:=BodyFirst; FChildAfter:=Output.Position;
      end;
      Output.EndInput(BodyFirst,Link.ClearPage,NextLine);
    end;
    Start:=Link.After;
  end;
  if Output<>nil then Output.Append(Text,Start,Limit);
end;
function TTeXProject.Expanded(const Text,Path:string; const Preamble:string):string;
var Output:TProjectText;
begin
  Warning:=''; if not MayHaveInputs(Text) then Exit(Text);
  if Preamble='' then FShortVerbs:=ShortVerbDelimiters(Text) else FShortVerbs:=ShortVerbDelimiters(Preamble);
  FIncludeOnly:=''; ScanInputs(Preamble,'',FIncludeOnly,False,FEngine); FBytes:=Length(Text); FStack.Clear; FStack.Add(ExpandFileName(Path));
  Output:=TProjectText.Create(Text);
  try Expand(Text,Path,Output,nil); Result:=Output.Finish; finally Output.Free; end;
end;
procedure TTeXProject.ParentContext(const Root,Child:string; var Preamble:string; out Before,After:string);
var Master:TTeXDocument; Text:string; Start,Limit:Integer;
begin
  Before:=''; After:=''; FChildPath:=Child; FChildFirst:=-1;
  try Text:=Expanded(ReadSource(Root),Root); finally FChildPath:=''; end;
  Master:=TTeXDocument.Create;
  try
    Master.Parse(Text); if Master.Preamble='' then Exit;
    Preamble:=Master.Preamble; Start:=Length(Preamble); Limit:=Master.BodyEnd;
    if (FChildFirst<Start) or (FChildAfter>Limit) then Exit;
    Before:=Copy(Text,Start+1,FChildFirst-Start);
    After:=Copy(Text,FChildAfter+1,Limit-FChildAfter);
  finally Master.Free; end;
end;
procedure TTeXProject.LinkedFiles(const Text,Path:string; Dest:TStrings);
begin
  Dest.Clear; Warning:=''; FIncludeOnly:=''; FShortVerbs:=ShortVerbDelimiters(Text);
  FBytes:=Length(Text); FStack.Clear; FStack.Add(ExpandFileName(Path)); Expand(Text,Path,nil,Dest);
end;
function TeXDirective(const Text,Key:string):string;
var P,A,Q:Integer; Name:string;
begin
  Result:=''; P:=1; if Pos('%',Text)=0 then Exit;
  while P<=Length(Text) do begin
    P:=PosEx('!',Text,P); if P=0 then Exit;
    A:=P-1; Inc(P);
    while (A>0) and (Text[A] in [' ',#9]) do Dec(A);
    if (A=0) or (Text[A]<>'%') or not SameText(Copy(Text,P,3),'TeX') then Continue;
    Dec(A); while (A>0) and (Text[A] in [' ',#9]) do Dec(A);
    if (A>0) and not (Text[A] in [#10,#13]) and
      not ((A=3) and (Copy(Text,1,3)=#$EF#$BB#$BF)) then Continue;
    A:=P+3; Q:=A;
    while (Q<=Length(Text)) and not (Text[Q] in ['=',#10,#13]) do Inc(Q);
    if (Q>Length(Text)) or (Text[Q]<>'=') then Continue;
    Name:=LowerCase(Trim(Copy(Text,A,Q-A))); if Name='ts-program' then Name:='program';
    if Name<>Key then Continue;
    A:=TeXHeader(Text).BeginAt; if (A>0) and (A<P) then Exit;
    A:=Q+1; Q:=TeXLineEnd(Text,A);
    Exit(Trim(Copy(Text,A,Q-A)));
  end;
end;
class function TTeXProject.RootFile(const Text,Path:string):string;
var Options,Name:string;
begin
  Result:=ResolveTeXInput(TeXDirective(Text,'root'),Path);
  if Result<>'' then Exit;
  DocumentClassOptions(Text,Options,Name);
  if Name='subfiles' then Result:=ResolveTeXInput(Options,Path);
end;
end.
