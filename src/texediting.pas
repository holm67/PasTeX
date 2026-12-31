unit TeXEditing;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, Contnrs, TeXMacros;
type
  TLabelRenames=class(TFPStringHashTable)
  private
    FSingleKey:string;
  public
    function Apply(const Source:string; var Caret:Integer; Anchor:PInteger=nil):string;
  end;
function EscapeTeXText(const Text:string; const Preserve:TSysCharSet=[]):string;
function ChangedLabels(const Before,After:string):TLabelRenames;
procedure LabelKeys(const Source:string; Keys:TStrings);
function RenameReferences(const Source,OldKey,NewKey:string; var Caret:Integer):string;
function SynchronizeReferences(const Before,After:string; var Anchor,Focus:Integer):string;
type
  TPackageUse=(puMathScript,puChinese,puCitations,puBooktabs,puDashrule,puMultirow,puSubfile);
  TPackageUses=set of TPackageUse;
const PreamblePackageUses:TPackageUses=[puMathScript,puChinese,puSubfile];
function ScanPackageUses(const Source:string):TPackageUses;
{ Preview jobs supply missing dependencies. Edits pass the set of dependencies
  whose use changed, so only those declarations can be added or removed. }
function SyncRequiredPackages(const Preamble,Engine:string; Needed:TPackageUses; const Master:string='';
  Changes:TPackageUses=[]):string;
function SyncPackages(const Preamble,Body:string; const Engine:string='pdflatex'):string;
implementation
uses TeXInputs, TeXUnicode, TeXBibliography, SourceRanges;

function EscapeTeXText(const Text:string; const Preserve:TSysCharSet):string;
var I,First:Integer; Part:string; Output:TAnsiStringBuilder;
begin
  First:=1; Output:=nil;
  try
    for I:=1 to Length(Text) do begin
      if (I<First) or (Text[I] in Preserve) then Continue;
      case Text[I] of
        '\':Part:='\textbackslash{}';
        '{','}','$','&','#','_','%':Part:='\'+Text[I];
        '~':Part:='\textasciitilde{}';
        '^':Part:='\textasciicircum{}';
        '<':Part:='\textless{}';
        '>':Part:='\textgreater{}';
        '|':Part:='\textbar{}';
        #10,#13,#9:Part:=' ';
        else Continue;
      end;
      if Length(Text)=1 then Exit(Part);
      if Output=nil then Output:=TAnsiStringBuilder.Create(Length(Text)+16);
      Output.Append(Text,First-1,I-First).Append(Part);
      First:=I+1;
      if (Text[I]=#13) and (I<Length(Text)) and (Text[I+1]=#10) and not (#10 in Preserve) then Inc(First);
    end;
    if Output=nil then Exit(Text);
    Result:=Output.Append(Text,First-1,Length(Text)-First+1).ToString;
  finally Output.Free; end;
end;

function NextCommand(const S:string; var P:Integer; UsesHan:PBoolean=nil):string;
var Start:Integer;
begin
  Result:='';
  while P<=Length(S) do begin
    if S[P]='%' then P:=TeXLineEnd(S,P)
    else if S[P]='\' then begin
      Start:=P;
      if not SkipTeXLiteral(S,P) then begin
        Result:=ReadTeXCommand(S,P);
        if not SkipURLTarget(S,Result,P) then Exit;
        if Result='href' then Continue;
      end;
      { Verbatim material still needs a font for the displayed characters. }
      if (UsesHan<>nil) and not UsesHan^ then
        while Start<P do
          if Byte(S[Start])<$E2 then Inc(Start)
          else if CTeXCodePoint(NextUTF8CodePoint(S,Start)) then begin UsesHan^:=True; Break; end;
    end else if (Byte(S[P])>=$E2) and (UsesHan<>nil) and not UsesHan^ then UsesHan^:=CTeXCodePoint(NextUTF8CodePoint(S,P))
    else Inc(P);
  end;
end;

function ScanPackageUses(const Source:string):TPackageUses;
var P,Q:Integer; Han:Boolean; Cmd:string;
begin
  Result:=[]; P:=1; Han:=False;
  while P<=Length(Source) do begin
    Cmd:=NextCommand(Source,P,@Han);
    if IsTeXInputCommand(Cmd) then Include(Result,puSubfile)
    else case Cmd of
      'mathscr':Include(Result,puMathScript);
      'toprule','midrule','bottomrule','cmidrule','addlinespace','specialrule','morecmidrules':Include(Result,puBooktabs);
      'hdashrule':Include(Result,puDashrule);
      'multirow':Include(Result,puMultirow);
      'citep','citet','citeauthor','citeyear','citeyearpar','citenum':Include(Result,puCitations);
      'cite':begin
        Q:=P; if Copy(Source,Q,1)='*' then Inc(Q);
        SkipTeXSpace(Source,Q);
        if Copy(Source,Q,1)='[' then begin
          ReadTeXGroup(Source,Q,'[',']'); SkipTeXSpace(Source,Q);
          if Copy(Source,Q,1)='[' then Include(Result,puCitations);
        end;
      end;
    end;
  end;
  if Han then Include(Result,puChinese);
end;

function SyncRequiredPackages(const Preamble,Engine:string; Needed:TPackageUses; const Master:string;
  Changes:TPackageUses):string;
const PackageNames:array[puMathScript..puMultirow] of string=('mathrsfs','ctex','natbib','booktabs','dashrule','multirow');
var P,B,I,Q,First,At,Start:Integer; Name,Value,Extra,EOL,Natbib:string; Kind:TPackageUse;
    RemoveScript,Changed,UnicodeEngine:Boolean; Item:TTeXPreambleItem;
  procedure Provided(const PackageName:string);
  begin
    if Pos('ctex',PackageName)=1 then Exclude(Needed,puChinese);
    if Item.Name='documentclass' then Exit;
    case PackageName of
      'mathrsfs':Exclude(Needed,puMathScript);
      'xeCJK','CJK','CJKutf8':Exclude(Needed,puChinese);
      'natbib','biblatex':Exclude(Needed,puCitations);
      'booktabs':Exclude(Needed,puBooktabs);
      'dashrule':Exclude(Needed,puDashrule);
      'multirow':Exclude(Needed,puMultirow);
    end;
  end;
begin
  Result:=Preamble;
  UnicodeEngine:=(Engine='xelatex') or (Engine='lualatex');
  { A linked file can use a package that the visible source never mentions. }
  RemoveScript:=(puMathScript in Changes) and (Pos('mathrsfs',Preamble)>0) and (Needed*[puMathScript,puSubfile]=[]);
  if RemoveScript or (Pos('\mathscr',Preamble)>0) or (UnicodeEngine and not (puChinese in Needed)) then begin
    Needed:=Needed+(ScanPackageUses(Preamble)*PreamblePackageUses);
    RemoveScript:=RemoveScript and (Needed*[puMathScript,puSubfile]=[]);
  end;
  if Changes<>[] then Needed:=Needed*Changes;
  if not UnicodeEngine then Exclude(Needed,puChinese);
  Exclude(Needed,puSubfile);
  if (Needed<>[]) and (Master<>'') then begin
    P:=1;
    while (Needed<>[]) and NextPreambleItem(Master,P,Item) do begin
      if Item.Name='begin' then Break;
      if not Item.Complete or ((Item.Name<>'documentclass') and not IsPackageCommand(Item.Name)) then Continue;
      I:=1;
      while I<=Length(Item.Argument) do Provided(Trim(StripTeXComments(NextTeXListItem(Item.Argument,I))));
    end;
  end;
  if (Needed=[]) and not RemoveScript then Exit;
  P:=1; First:=0; At:=0;
  while NextPreambleItem(Result,P,Item) do begin
    if Item.Name='begin' then begin At:=Item.Start; Break; end;
    if (Item.Name<>'documentclass') and not IsPackageCommand(Item.Name) then Continue;
    if not Item.Complete then Exit(Preamble);
    if (First=0) and IsPackageCommand(Item.Name) then First:=Item.Start;
    Changed:=False; I:=1; Value:='';
    while I<=Length(Item.Argument) do begin
      Start:=I; Name:=Trim(StripTeXComments(NextTeXListItem(Item.Argument,I)));
      Provided(Name);
      if Item.Name='documentclass' then Continue;
      if RemoveScript and (Name='mathrsfs') and (Pos('%',Item.Argument)=0) then begin Changed:=True; Continue; end;
      if RemoveScript then begin
        if Value<>'' then Value:=Value+',';
        Value:=Value+Copy(Item.Argument,Start,I-Start-1);
      end;
    end;
    if Changed then begin
      if Trim(Value)='' then begin
        Q:=P; SkipTeXSpace(Result,Q);
        if Copy(Result,Q,1)='[' then Continue;
        Delete(Result,Item.Start,P-Item.Start); P:=Item.Start;
      end else begin
        B:=P-1-Length(Item.Argument); Delete(Result,B,Length(Item.Argument)); Insert(Value,Result,B);
        P:=B+Length(Value)+1;
      end;
    end;
  end;
  if At=0 then At:=Length(Result)+1;
  Extra:=''; EOL:=SourceLineBreak(Preamble);
  for Kind:=puMathScript to puMultirow do if (Kind in Needed) and (Kind<>puCitations) then
    Extra:=Extra+'\usepackage{'+PackageNames[Kind]+'}'+EOL;
  { Hyperref detects natbib at load time. }
  Natbib:='';
  if puCitations in Needed then begin
    Natbib:='\usepackage[numbers,square]{natbib}'+EOL;
    if First=0 then Extra:=Natbib+Extra;
  end;
  InsertSourceLines(Result,At,Extra);
  if First>0 then InsertSourceLines(Result,First,Natbib);
end;

function SyncPackages(const Preamble,Body:string; const Engine:string):string;
begin Result:=SyncRequiredPackages(Preamble,Engine,ScanPackageUses(Body),'',[Low(TPackageUse)..High(TPackageUse)]); end;

procedure LabelKeys(const Source:string; Keys:TStrings);
var P:Integer; Key:string; Closed:Boolean;
begin
  Keys.Clear; P:=1;
  while P<=Length(Source) do if NextCommand(Source,P)='label' then begin
    Key:=ReadLabelKey(Source,P,@Closed);
    if Closed then Keys.Add(Key);
  end;
end;

function TLabelRenames.Apply(const Source:string; var Caret:Integer; Anchor:PInteger):string;
var P,B,I,First,Last,GroupIndex,Groups:Integer; Cmd,Key:string; Open,Close:Char;
    Closed:Boolean; Edits:TSourceEdits; Flags:TReferenceFlags; Entry:THTStringNode;
begin
  if (Pos('ref',Source)=0) or ((FSingleKey<>'') and (Pos(FSingleKey,Source)=0)) then Exit(Source);
  P:=1; Edits:=Default(TSourceEdits);
  while P<=Length(Source) do begin
    Cmd:=NextCommand(Source,P);
    Flags:=ReferenceFlags(Cmd);
    if (Flags=[]) and (Cmd<>'hyperref') then Continue;
    if (P<=Length(Source)) and (Source[P]='*') then Inc(P);
    Open:='{'; Close:='}'; if Cmd='hyperref' then begin Open:='['; Close:=']'; end;
    Groups:=1+Ord(rfRange in Flags);
    for GroupIndex:=1 to Groups do begin
      SkipTeXSpace(Source,P); B:=P; Key:=ReadTeXGroup(Source,P,Open,Close,False,@Closed);
      if not Closed then Break;
      First:=1;
      repeat
        I:=0;
        if rfList in Flags then I:=TopLevelDelimiter(Key,',',First);
        if I=0 then I:=Length(Key)+1;
        Last:=I;
        while (First<Last) and (Key[First]<=' ') do Inc(First);
        while (Last>First) and (Key[Last-1]<=' ') do Dec(Last);
        Entry:=THTStringNode(Find(Copy(Key,First,Last-First)));
        if Entry<>nil then Edits.Add(Source,B+First-1,B+Last-1,Entry.Data);
        First:=I+1;
      until I>Length(Key);
    end;
  end;
  Result:=Edits.Apply(Source);
  Caret:=Edits.MapOffset(Caret,True);
  if Anchor<>nil then Anchor^:=Edits.MapOffset(Anchor^,True);
end;

function RenameReferences(const Source,OldKey,NewKey:string; var Caret:Integer):string;
var Changes:TLabelRenames;
begin
  Changes:=TLabelRenames.CreateWith(1,@RSHash);
  try Changes[OldKey]:=NewKey; Changes.FSingleKey:=OldKey; Result:=Changes.Apply(Source,Caret);
  finally Changes.Free; end;
end;
procedure PairLabelKeys(OldKeys,NewKeys:TStrings);
type PMatch=^TMatch; TMatch=record Next:PMatch; OldFound,NewFound:Boolean; end;
var I,A,B:Integer; Matches:array of TMatch; Positions:TFPDataHashTable; Item:PMatch;
begin
  if OldKeys.Count=1 then Exit;
  { Pair moved declarations first. Keep duplicate keys in source order
    while a pasted block is being edited. }
  SetLength(Matches,NewKeys.Count);
  Positions:=TFPDataHashTable.CreateWith(NewKeys.Count,@RSHash);
  try
    for I:=NewKeys.Count-1 downto 0 do begin
      Matches[I].Next:=Positions[NewKeys[I]];
      Positions[NewKeys[I]]:=@Matches[I];
    end;
    for I:=OldKeys.Count-1 downto 0 do begin
      Item:=Positions[OldKeys[I]]; if Item=nil then Continue;
      Positions[OldKeys[I]]:=Item^.Next;
      Matches[I].OldFound:=True; Item^.NewFound:=True;
    end;
  finally Positions.Free; end;
  A:=0; B:=0;
  for I:=0 to High(Matches) do begin
    if not Matches[I].OldFound then begin OldKeys[A]:=OldKeys[I]; Inc(A); end;
    if not Matches[I].NewFound then begin NewKeys[B]:=NewKeys[I]; Inc(B); end;
  end;
  while OldKeys.Count>A do OldKeys.Delete(OldKeys.Count-1);
  while NewKeys.Count>B do NewKeys.Delete(NewKeys.Count-1);
end;
function ChangedLabels(const Before,After:string):TLabelRenames;
var OldKeys,NewKeys:TStringList; I:Integer;
begin
  Result:=nil;
  if (Before=After) or (Pos('\label',Before)=0) or (Pos('\label',After)=0) then Exit;
  OldKeys:=TStringList.Create; NewKeys:=TStringList.Create;
  try
    LabelKeys(Before,OldKeys); LabelKeys(After,NewKeys);
    if (OldKeys.Count<>NewKeys.Count) or OldKeys.Equals(NewKeys) then Exit;
    PairLabelKeys(OldKeys,NewKeys); if OldKeys.Count=0 then Exit;
    Result:=TLabelRenames.CreateWith(OldKeys.Count,@RSHash);
    try
      for I:=OldKeys.Count-1 downto 0 do Result[OldKeys[I]]:=NewKeys[I];
      if OldKeys.Count=1 then Result.FSingleKey:=OldKeys[0];
    except Result.Free; raise; end;
  finally NewKeys.Free; OldKeys.Free; end;
end;
function SynchronizeReferences(const Before,After:string; var Anchor,Focus:Integer):string;
var Changes:TLabelRenames;
begin
  Changes:=ChangedLabels(Before,After); if Changes=nil then Exit(After);
  try Result:=Changes.Apply(After,Focus,@Anchor);
  finally Changes.Free; end;
end;
end.
