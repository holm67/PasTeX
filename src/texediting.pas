unit TeXEditing;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, TeXMacros;
procedure LabelKeys(const Source:string; Keys:TStrings);
function RenameReferences(const Source,OldKey,NewKey:string; var Caret:Integer):string;
procedure ChangedLabels(const Before,After:string; OldKeys,NewKeys:TStrings);
function RenameReferenceKeys(const Source:string; OldKeys,NewKeys:TStrings; var Caret:Integer; Anchor:PInteger=nil):string;
function SynchronizeReferences(const Before,After:string; var Anchor,Focus:Integer):string;
type
  TPackageUse=(puMathScript,puChinese,puCitations,puBooktabs,puDashrule,puMultirow,puSubfile);
  TPackageUses=set of TPackageUse;
function ScanPackageUses(const Source:string):TPackageUses;
function SyncRequiredPackages(const Preamble,Engine:string; Needed:TPackageUses):string;
function SyncPackages(const Preamble,Body:string; const Engine:string='pdflatex'):string;
implementation
uses TeXInputs, TeXUnicode, TeXBibliography, SourceRanges;

function ReadHan(const S:string; var P:Integer):Boolean;
var Code:Cardinal;
begin
  Code:=NextUTF8CodePoint(S,P);
  Result:=((Code>=$2E80) and (Code<=$9FFF)) or ((Code>=$F900) and (Code<=$FAFF)) or
    ((Code>=$20000) and (Code<=$323AF));
end;

function NextCommand(const S:string; var P:Integer; out Start:Integer; UsesHan:PBoolean=nil):string;
begin
  Result:='';
  while P<=Length(S) do begin
    if S[P]='%' then begin while (P<=Length(S)) and (S[P]<>#10) do Inc(P); end
    else if S[P]='\' then begin
      Start:=P;
      if not SkipTeXLiteral(S,P) then Exit(ReadTeXCommand(S,P));
      { Verbatim material still needs a font for the displayed characters. }
      if (UsesHan<>nil) and not UsesHan^ then
        while Start<P do
          if Byte(S[Start])<$E2 then Inc(Start)
          else if ReadHan(S,Start) then begin UsesHan^:=True; Break; end;
    end else if (Byte(S[P])>=$E2) and (UsesHan<>nil) and not UsesHan^ then UsesHan^:=ReadHan(S,P)
    else Inc(P);
  end;
end;

function ScanPackageUses(const Source:string):TPackageUses;
var P,A,Q:Integer; Han:Boolean; Cmd:string;
begin
  Result:=[]; P:=1; Han:=False;
  while P<=Length(Source) do begin
    Cmd:=NextCommand(Source,P,A,@Han);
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

function SyncRequiredPackages(const Preamble,Engine:string; Needed:TPackageUses):string;
const PackageNames:array[puMathScript..puMultirow] of string=('mathrsfs','ctex','natbib','booktabs','dashrule','multirow');
var P,B,I,Q,First,At,Start:Integer; Name,Value,Extra,EOL,Natbib:string; Kind:TPackageUse;
    RemoveScript,Changed,UnicodeEngine:Boolean; Item:TTeXPreambleItem;
begin
  Result:=Preamble;
  UnicodeEngine:=(Engine='xelatex') or (Engine='lualatex');
  { A linked file can use a package that the visible source never mentions. }
  RemoveScript:=(Pos('mathrsfs',Preamble)>0) and not (puMathScript in Needed) and not (puSubfile in Needed);
  if RemoveScript or (Pos('\mathscr',Preamble)>0) or (UnicodeEngine and not (puChinese in Needed)) then begin
    Needed:=Needed+(ScanPackageUses(Preamble)*[puMathScript,puSubfile,puChinese]);
    RemoveScript:=RemoveScript and (Needed*[puMathScript,puSubfile]=[]);
  end;
  if not UnicodeEngine then Exclude(Needed,puChinese);
  Exclude(Needed,puSubfile);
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
      if Pos('ctex',Name)=1 then Exclude(Needed,puChinese);
      if Item.Name='documentclass' then Continue;
      case Name of
        'mathrsfs':begin
          Exclude(Needed,puMathScript);
          if RemoveScript and (Pos('%',Item.Argument)=0) then begin Changed:=True; Continue; end;
        end;
        'xeCJK','CJK','CJKutf8':Exclude(Needed,puChinese);
        'natbib','biblatex':Exclude(Needed,puCitations);
        'booktabs':Exclude(Needed,puBooktabs);
        'dashrule':Exclude(Needed,puDashrule);
        'multirow':Exclude(Needed,puMultirow);
      end;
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
begin Result:=SyncRequiredPackages(Preamble,Engine,ScanPackageUses(Body)); end;

procedure LabelKeys(const Source:string; Keys:TStrings);
var P,A:Integer; Key:string; Closed:Boolean;
begin
  Keys.Clear; P:=1;
  while P<=Length(Source) do if NextCommand(Source,P,A)='label' then begin
    Key:=ReadTeXGroup(Source,P,'{','}',False,@Closed);
    if Closed then Keys.Add(Key);
  end;
end;

function RenameReferenceKeys(const Source:string; OldKeys,NewKeys:TStrings; var Caret:Integer; Anchor:PInteger):string;
var P,A,B,I,J,Start,GroupIndex,Groups:Integer; Cmd,Key,Value,Part,Name:string; Open,Close:Char; Closed:Boolean;
  procedure Adjust(var Offset:Integer);
  begin
    if Offset>=P-1 then Inc(Offset,Length(Value)-Length(Key))
    else if Offset>B then Offset:=Min(Offset,B+Length(Value));
  end;
begin
  Result:=Source;
  if (OldKeys.Count=0) or (Pos('\',Source)=0) then Exit;
  P:=1;
  while P<=Length(Result) do begin
    Cmd:=NextCommand(Result,P,A);
    if not IsLabelReference(Cmd) and (Cmd<>'hyperref') then Continue;
    if (P<=Length(Result)) and (Result[P]='*') then Inc(P);
    Open:='{'; Close:='}'; if Cmd='hyperref' then begin Open:='['; Close:=']'; end;
    Groups:=1; if (Cmd='crefrange') or (Cmd='Crefrange') then Groups:=2;
    for GroupIndex:=1 to Groups do begin
      SkipTeXSpace(Result,P); B:=P; Key:=ReadTeXGroup(Result,P,Open,Close,False,@Closed);
      if not Closed then Break;
      Value:=''; Start:=1;
      for I:=1 to Length(Key)+1 do if (I>Length(Key)) or (Key[I]=',') then begin
        Part:=Copy(Key,Start,I-Start); Name:=Trim(Part); J:=0;
        while (J<OldKeys.Count) and (OldKeys[J]<>Name) do Inc(J);
        if (J<OldKeys.Count) and (J<NewKeys.Count) then begin
          if Name='' then Part:=NewKeys[J]
          else Part:=Copy(Part,1,Length(Part)-Length(TrimLeft(Part)))+NewKeys[J]+Copy(Part,Length(TrimRight(Part))+1,MaxInt);
        end;
        Value:=Value+Part;
        if I<=Length(Key) then Value:=Value+',';
        Start:=I+1;
      end;
      if Key=Value then Continue;
      Adjust(Caret); if Anchor<>nil then Adjust(Anchor^);
      Delete(Result,B+1,Length(Key)); Insert(Value,Result,B+1);
      Inc(P,Length(Value)-Length(Key));
    end;
  end;
end;

function RenameReferences(const Source,OldKey,NewKey:string; var Caret:Integer):string;
var OldKeys,NewKeys:TStringList;
begin
  OldKeys:=TStringList.Create; NewKeys:=TStringList.Create;
  try OldKeys.Add(OldKey); NewKeys.Add(NewKey); Result:=RenameReferenceKeys(Source,OldKeys,NewKeys,Caret);
  finally NewKeys.Free; OldKeys.Free; end;
end;
procedure ChangedLabels(const Before,After:string; OldKeys,NewKeys:TStrings);
var I,J:Integer;
begin
  if OldKeys is TStringList then TStringList(OldKeys).CaseSensitive:=True;
  if NewKeys is TStringList then TStringList(NewKeys).CaseSensitive:=True;
  LabelKeys(Before,OldKeys); LabelKeys(After,NewKeys);
  if OldKeys.Equals(NewKeys) then begin OldKeys.Clear; NewKeys.Clear; Exit; end;
  { A moved declaration retains its key. Match existing keys before pairing
    renamed declarations, so moving table rows cannot retarget references. }
  for I:=OldKeys.Count-1 downto 0 do begin
    J:=NewKeys.IndexOf(OldKeys[I]);
    if J>=0 then begin OldKeys.Delete(I); NewKeys.Delete(J); end;
  end;
  if OldKeys.Count<>NewKeys.Count then begin OldKeys.Clear; NewKeys.Clear; end;
end;
function SynchronizeReferences(const Before,After:string; var Anchor,Focus:Integer):string;
var OldKeys,NewKeys:TStringList;
begin
  Result:=After;
  if (Before=After) or (Pos('\label',Before)=0) or (Pos('\label',After)=0) then Exit;
  OldKeys:=TStringList.Create; NewKeys:=TStringList.Create;
  try
    ChangedLabels(Before,After,OldKeys,NewKeys);
    Result:=RenameReferenceKeys(After,OldKeys,NewKeys,Focus,@Anchor);
  finally NewKeys.Free; OldKeys.Free; end;
end;
end.
