unit TeXDocument;
{ SPDX-License-Identifier: GPL-3.0-or-later }

{$mode objfpc}{$H+}{$modeswitch advancedrecords}

interface

uses Classes, SysUtils, Math, Contnrs, TeXEditing;

type
  TTeXDocument = class;
  { Immutable groups of paragraph references can be shared by both stacks. }
  TDocumentSnapshot=class
  private type
    TSnapshotText=record
      Flat:string;
      Parts:TStringArray;
      procedure Capture(const Value:string);
      function Matches(const Value:string):Boolean;
      function Text:string;
    end;
  private
    FGroups:array of array of TSnapshotText;
    FCount,BlockIndex,Caret:Integer;
    FHeader,FFooter:TSnapshotText;
    FPreambleOnly:Boolean;
    function GetPreamble:string;
    function GetBlock(Index:Integer):string;
    procedure Apply(Document:TTeXDocument);
  public
    property Preamble:string read GetPreamble;
    constructor Create(Document:TTeXDocument; Base:TDocumentSnapshot; Index,Offset:Integer);
    property Count:Integer read FCount;
    property Blocks[Index:Integer]:string read GetBlock;
  end;
  TDocumentHistory = class
  private
    FStack:array[Boolean] of TObjectList;
    FActionDepth:Integer;
    FRecorded:Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure BeginAction;
    procedure EndAction;
    procedure Remember(Document:TTeXDocument; BlockIndex,Caret:Integer);
    function Count(Undoing:Boolean):Integer;
    function Previous(Undoing:Boolean; Steps:Integer):TDocumentSnapshot;
    function Restore(Document:TTeXDocument; Undoing:Boolean; Steps:Integer; var BlockIndex,Caret:Integer):Boolean;
  end;
  TTeXDocument = class
  private
    type TSourceCache=record Text,Header,Footer:string; end;
    TBlockDeclarations=record
      Source,Text:string;
      Offset:Integer;
      Packages:TPackageUses;
      CJK:Boolean;
    end;
  private
    FBlocks:TStringList;
    FHistory:TDocumentHistory;
    FOffsets:array of Integer;
    FIndexed:Boolean;
    FBlockDeclarations:array of TBlockDeclarations;
    FDeclarations,FDeclarationHeader:string;
    FSnapshot,FProjectSnapshot:TSourceCache;
    FShortVerbs:TSysCharSet;
    FDeclarationRevision,FBlockRevision:QWord;
    FDeclarationsIndexed,FBodyCJK:Boolean;
    FRequiredPackages,FPreamblePackages,FObservedPackages:TPackageUses;
    function CachedSource(var Cache:TSourceCache; const Header,Footer:string):string;
    function GetHistory:TDocumentHistory;
    function ParseSource(const Source:string; FullFile:Boolean):Integer;
    procedure IndexBlocks;
    procedure IndexDeclarations;
  public
    Preamble, Ending: string;
    PreambleOnly: Boolean;
    property Blocks:TStringList read FBlocks;
    property BlockRevision:QWord read FBlockRevision;
    constructor Create;
    destructor Destroy; override;
    property History:TDocumentHistory read GetHistory;
    procedure Assign(Other:TTeXDocument);
    function RequiredPackages:TPackageUses;
    function TakePackageChanges:TPackageUses;
    function SourceHasCJK:Boolean;
    function BlockHasCJK(Index:Integer):Boolean;
    function EditParagraph(Index:Integer; const Value:string; var Anchor,Caret:Integer):Boolean;
    procedure Parse(const Source: string);
    { Returns the index of a single changed paragraph, or -1. }
    function ParseFile(const Source: string):Integer;
    function EditWord(Index:Integer; const Before,After:string):Boolean;
    function BodyEnd:Integer;
    function BodyCaretLimit(AtEnd:Boolean):Integer;
    function Source: string;
    function ProjectSource(const Header,Footer:string):string;
    function SourceWith(const Header,Footer:string; First:Integer=0; After:Integer=MaxInt):string;
    function PreviewSource: string;
    function SourceOffset(BlockIndex,LocalOffset:Integer):Integer;
    function DeclarationOffset(BlockIndex:Integer):Integer;
    function DeclarationsBefore(BlockIndex:Integer):string;
    function DeclarationRevision:QWord;
    procedure LocateOffset(Offset:Integer; out BlockIndex,LocalOffset:Integer);
  end;
function WordEditRange(const Before,After:string; out First,OldEnd,NewEnd:Integer):Boolean;
function CompilableTeXDocument(const Source:string):Boolean;
function HasTeXDocumentClass(const Source:string):Boolean;
function IsGeneratedTeXCommand(const Command:string):Boolean;
function IsContentsTeXCommand(const Command:string):Boolean;
function TeXCounterSetting(const Source,Name:string; DefaultValue:Integer):Integer;
function IsGeneratedTeXBlock(const Source:string):Boolean;

implementation

uses FormulaRender, TeXMacros, TeXSectioning, BeamerModel, SourceRanges, TeXUnicode;
type
  TDocumentBlocks=class(TStringList)
  private
    FDocument:TTeXDocument;
  protected
    procedure Changed; override;
  public
    constructor Create(Document:TTeXDocument);
  end;
constructor TDocumentBlocks.Create(Document:TTeXDocument);
begin inherited Create; FDocument:=Document; end;
procedure TDocumentBlocks.Changed;
begin
  { Invalidate even inside BeginUpdate: selection mapping can be queried
    during a grouped edit, before TStringList delivers its OnChange event. }
  if FDocument<>nil then begin
    Inc(FDocument.FBlockRevision); FDocument.FIndexed:=False; FDocument.FDeclarationsIndexed:=False;
    FDocument.FSnapshot.Text:='';
    if FDocument.FProjectSnapshot.Text<>'' then FDocument.FProjectSnapshot:=Default(TTeXDocument.TSourceCache);
  end;
  inherited;
end;
procedure TTeXDocument.IndexBlocks;
var I:Integer;
begin
  if FIndexed then Exit;
  SetLength(FOffsets,FBlocks.Count+1); FOffsets[0]:=0;
  for I:=0 to FBlocks.Count-1 do FOffsets[I+1]:=FOffsets[I]+Length(FBlocks[I]);
  FIndexed:=True;
end;
procedure AppendSource(var Dest:string; const Text:string; var Position:Integer);
begin
  if Text<>'' then Move(Text[1],Dest[Position],Length(Text));
  Inc(Position,Length(Text));
end;
procedure TTeXDocument.IndexDeclarations;
var I,Size,Position:Integer; Changed:Boolean; BlockText,AllDeclarations,Visible:string; Delimiters:TSysCharSet;
begin
  if FDeclarationHeader<>Preamble then begin
    Delimiters:=ShortVerbDelimiters(Preamble); FDeclarationHeader:=Preamble;
    if PreambleOnly then FPreamblePackages:=[]
    else FPreamblePackages:=ScanPackageUses(Preamble)*PreamblePackageUses;
    if Delimiters<>FShortVerbs then begin
      FShortVerbs:=Delimiters; FBlockDeclarations:=nil; FDeclarationsIndexed:=False;
    end;
  end;
  if FDeclarationsIndexed then Exit;
  SetLength(FBlockDeclarations,FBlocks.Count);
  Size:=0; Changed:=False; FRequiredPackages:=[]; FBodyCJK:=False;
  for I:=0 to High(FBlockDeclarations) do with FBlockDeclarations[I] do begin
    if Source<>FBlocks[I] then begin
      Source:=FBlocks[I]; Visible:=MaskShortVerbs(Source,FShortVerbs);
      BlockText:=TeXContextDeclarations(Visible,False,True);
      Packages:=ScanPackageUses(Visible);
      { Source fonts cover comments and literal text as well as printed text. }
      CJK:=(puChinese in Packages) or ContainsCJK(Source);
      if BlockText<>Text then begin
        Text:=BlockText; Changed:=True;
      end;
    end;
    Offset:=Size; Inc(Size,Length(Text)); FRequiredPackages:=FRequiredPackages+Packages;
    if CJK then FBodyCJK:=True;
  end;
  if Changed or (Size<>Length(FDeclarations)) then begin
    { Store the declaration stream once, with a prefix boundary per block. }
    SetLength(AllDeclarations,Size); Position:=1;
    for I:=0 to High(FBlockDeclarations) do AppendSource(AllDeclarations,FBlockDeclarations[I].Text,Position);
    if AllDeclarations<>FDeclarations then begin FDeclarations:=AllDeclarations; Inc(FDeclarationRevision); end;
  end;
  FDeclarationsIndexed:=True;
end;
function TTeXDocument.RequiredPackages:TPackageUses;
begin IndexDeclarations; Result:=FRequiredPackages; end;
function TTeXDocument.TakePackageChanges:TPackageUses;
var Current:TPackageUses;
begin
  IndexDeclarations;
  Current:=FRequiredPackages+FPreamblePackages;
  Result:=Current >< FObservedPackages;
  FObservedPackages:=Current;
end;
function TTeXDocument.SourceHasCJK:Boolean;
begin IndexDeclarations; Result:=FBodyCJK or ContainsCJK(Preamble) or ContainsCJK(Ending); end;
function TTeXDocument.BlockHasCJK(Index:Integer):Boolean;
begin IndexDeclarations; Result:=FBlockDeclarations[Index].CJK; end;

function TTeXDocument.EditParagraph(Index:Integer; const Value:string; var Anchor,Caret:Integer):Boolean;
var Changes:TLabelRenames; Previous,Text,Updated:string; J,Dummy:Integer;
begin
  Previous:=Blocks[Index]; Blocks[Index]:=Value;
  Changes:=ChangedLabels(Previous,Value); Result:=Changes<>nil; if not Result then Exit;
  try
    Dummy:=0;
    Preamble:=Changes.Apply(Preamble,Dummy);
    Ending:=Changes.Apply(Ending,Dummy);
    for J:=0 to Blocks.Count-1 do begin
      Text:=Blocks[J];
      if J=Index then Updated:=Changes.Apply(Text,Caret,@Anchor)
      else Updated:=Changes.Apply(Text,Dummy);
      if Text<>Updated then Blocks[J]:=Updated;
    end;
  finally Changes.Free; end;
end;

function TTeXDocument.DeclarationOffset(BlockIndex:Integer):Integer;
begin
  IndexDeclarations;
  if BlockIndex<0 then Exit(0);
  if BlockIndex>=Length(FBlockDeclarations) then Exit(Length(FDeclarations));
  Result:=FBlockDeclarations[BlockIndex].Offset;
end;
function TTeXDocument.DeclarationsBefore(BlockIndex:Integer):string;
var Size:Integer;
begin
  Size:=DeclarationOffset(BlockIndex);
  Result:=Copy(FDeclarations,1,Size);
end;
function TTeXDocument.DeclarationRevision:QWord;
begin IndexDeclarations; Result:=FDeclarationRevision; end;
function TeXCounterSetting(const Source,Name:string; DefaultValue:Integer):Integer;
var P,Value:Integer; Command,Target,Text:string;
begin
  Result:=DefaultValue; P:=1;
  while NextTeXCommand(Source,P,Command) do begin
    if (Command='begin') and (ReadTeXGroup(Source,P,'{','}')='document') then Break;
    if (Command<>'setcounter') and (Command<>'addtocounter') then Continue;
    Target:=ReadTeXGroup(Source,P,'{','}'); Text:=ReadTeXGroup(Source,P,'{','}');
    if (Target<>Name) or not TryStrToInt(Trim(Text),Value) then Continue;
    if Command='setcounter' then Result:=Value
    else Result:=EnsureRange(Int64(Result)+Value,Low(Integer),High(Integer));
  end;
end;
function IsContentsTeXCommand(const Command:string):Boolean;
begin Result:=(Command='tableofcontents') or (Command='listoffigures') or (Command='listoftables'); end;
function IsGeneratedTeXCommand(const Command:string):Boolean;
begin
  Result:=(Command='maketitle') or IsContentsTeXCommand(Command) or (Command='bibliography') or
    (Command='printbibliography') or (Command='printbibliogrphy');
end;
function BibliographySetupOnly(const Source:string; P,After:Integer):Boolean;
var Command:string;
begin
  Result:=True;
  while P<After do begin
    SkipTeXSpace(Source,P); if P>=After then Break;
    if Source[P]<>'\' then Exit(False); Command:=ReadTeXCommand(Source,P);
    if (Command<>'bibliographystyle') and (Command<>'nocite') then Exit(False);
    SkipTeXSpace(Source,P); ReadTeXGroup(Source,P,'{','}');
  end;
end;
function IsGeneratedTeXBlock(const Source:string):Boolean;
var P:Integer; Command:string;
begin
  Result:=False; P:=1;
  while P<=Length(Source) do begin
    SkipTeXSpace(Source,P); if P>Length(Source) then Break;
    if Source[P]<>'\' then Exit(False); Command:=ReadTeXCommand(Source,P);
    if IsGeneratedTeXCommand(Command) then Result:=True
    else if (Command<>'bibliographystyle') and (Command<>'nocite') then Exit(False);
    SkipTeXSpace(Source,P);
    while Copy(Source,P,1)='[' do begin ReadTeXGroup(Source,P,'[',']'); SkipTeXSpace(Source,P); end;
    if Copy(Source,P,1)='{' then ReadTeXGroup(Source,P,'{','}');
  end;
end;
function TTeXDocument.GetHistory:TDocumentHistory;
begin
  if FHistory=nil then FHistory:=TDocumentHistory.Create;
  Result:=FHistory;
end;

procedure TTeXDocument.Assign(Other:TTeXDocument);
begin
  if Other=Self then Exit;
  Blocks.Assign(Other.Blocks); Preamble:=Other.Preamble; Ending:=Other.Ending; PreambleOnly:=Other.PreambleOnly;
  FSnapshot:=Other.FSnapshot; FProjectSnapshot:=Other.FProjectSnapshot;
end;

{$I documenthistory.inc}

function CompilableTeXDocument(const Source:string):Boolean;
var Header:TTeXHeader;
begin
  Header:=TeXHeader(Source);
  Result:=(Header.ClassAt>0) and (Header.BeginAt>0);
end;
function HasTeXDocumentClass(const Source:string):Boolean;
begin Result:=TeXHeader(Source,True).ClassAt>0; end;

constructor TTeXDocument.Create;
begin
  FBlocks := TDocumentBlocks.Create(Self);
end;

destructor TTeXDocument.Destroy;
begin
  FHistory.Free;
  Blocks.Free;
  inherited Destroy;
end;

function TTeXDocument.ParseSource(const Source:string; FullFile:Boolean):Integer;
var
  Header:TTeXHeader;
  Body,Env,Math,Command,OldEnding,OldHeader:string;
  Unclosed:TUnclosedTests;
  ShortVerbs:TSysCharSet;
  I,J,Start,Depth,Environments,Block,Changed:Integer;
  Q:Integer;
  C: Char;
  Closed,Presentation:Boolean;
  Frame:TBeamerFrame;
  procedure Emit(After:Integer);
  var Old:string; Count:Integer;
  begin
    { Keep unchanged strings shared with the undo history and preview. }
    Count:=After-Start;
    if Block>=Blocks.Count then begin
      Blocks.Add(Copy(Body,Start,Count)); Changed:=-1;
    end else begin
      Old:=Blocks[Block];
      if (Length(Old)<>Count) or ((Count>0) and not CompareMem(PChar(Old),PChar(Body)+Start-1,Count)) then begin
        Blocks[Block]:=Copy(Body,Start,Count);
        if Changed=-2 then Changed:=Block else Changed:=-1;
      end;
    end;
    Start:=After; Inc(Block);
  end;
  procedure EndPrecedingText;
  var K:Integer;
  begin
    K:=Start; while (K<I) and (Body[K]<=' ') do Inc(K);
    if K<I then Emit(I);
  end;
  function GeneratedEnd(P:Integer):Integer;
  begin
    Result:=0;
    if Command='appendix' then begin SkipTeXSpace(Body,P); Exit(P); end;
    if not IsGeneratedTeXCommand(Command) then Exit;
    SkipTeXSpace(Body,P);
    while Copy(Body,P,1)='[' do begin ReadTeXGroup(Body,P,'[',']'); SkipTeXSpace(Body,P); end;
    if Copy(Body,P,1)='{' then ReadTeXGroup(Body,P,'{','}');
    SkipTeXSpace(Body,P); Result:=P;
  end;
  function HeadingEnd(P:Integer):Integer;
  var Starred,Closed:Boolean;
  begin
    Result:=0; if SectionIndex(Command)<0 then Exit;
    P:=SectionTitleAt(Body,P,Starred); if P=0 then Exit;
    ReadTeXGroup(Body,P,'{','}',False,@Closed); if not Closed then Exit;
    SkipTeXSpace(Body,P); Result:=P;
  end;
begin
  { The caller may be passing a field of this document. Retain its bytes
    across edits and scan by absolute position in the same string. }
  Body:=Source; Result:=-1; Block:=0; Changed:=-2;
  OldEnding:=Ending; Ending:=''; OldHeader:=Preamble;
  Header:=TeXHeader(Body);
  PreambleOnly:=FullFile and ((Header.ClassAt=0) or (Header.BeginAt=0));
  if PreambleOnly then begin Blocks.Clear; Preamble:=Body; Exit; end;
  Preamble:=Copy(Body,1,Header.Size);
  ShortVerbs:=ShortVerbDelimiters(Preamble);
  Presentation:=BeamerSettings(Preamble).Enabled;
  I:=Header.Size+1; Start:=I;
  Depth := 0;
  Environments := 0;
  Math := '';
  while I <= Length(Body) do
  begin
    C := Body[I];
    if (C in ShortVerbs) and SkipShortVerb(Body,I) then Continue;
    if C = '%' then
    begin
      I:=TeXLineEnd(Body,I);
      Continue;
    end;
    if C = '\' then
    begin
      Q:=I;
      if SkipTeXConditional(Body,Q,@Unclosed,ShortVerbs) then begin I:=Q; Continue; end;
      Q:=I; if not ReadVisibleCommand(Body,Q,Command) or SkipURLTarget(Body,Command,Q) then begin I:=Q; Continue; end;
      if (Depth=0) and (Environments=0) and (Math='') then
      begin
        if Presentation and ReadBeamerFrame(Body,I,Frame) then begin
          J:=Frame.After; while (J<=Length(Body)) and (Body[J] in [' ',#9,#10,#13]) do Inc(J);
          Emit(J); I:=J; Continue;
        end;
        if not Presentation and ((Command='twocolumn') or (Command='onecolumn')) then begin
          EndPrecedingText;
          J:=Q; SkipTeXSpace(Body,J);
          if (Command='twocolumn') and (Copy(Body,J,1)='[') then begin
            ReadTeXGroup(Body,J,'[',']',False,@Closed);
            if Closed then begin SkipTeXSpace(Body,J); Emit(J); I:=J; Continue; end;
          end;
        end;
        J:=GeneratedEnd(Q);
        if (J>0) and not Presentation then begin
          { Generated material is a separate read-only object, even when
            adjacent commands have no blank source line between them. }
          if not BibliographySetupOnly(Body,Start,I) then Emit(I);
          Emit(J); I:=J; Continue;
        end;
        J:=HeadingEnd(Q);
        if (J>0) and not Presentation then
        begin
          Q:=Start; while (Q<I) and (Body[Q]<=' ') do Inc(Q);
          if Q<I then Emit(I);
          { A run-in heading starts a paragraph, but source blank lines after
            its title do not separate it from the following text (@xsect). }
          if (Command<>'paragraph') and (Command<>'subparagraph') then Emit(J);
          I:=J; Continue;
        end;
      end;
      if (Command='begingroup') or (Command='bgroup') or (Command='endgroup') or (Command='egroup') then
      begin
        if (Command='begingroup') or (Command='bgroup') then Inc(Depth)
        else if Depth>0 then Dec(Depth);
        I:=Q; Continue;
      end
      else if (Command='begin') or (Command='end') then
      begin
        Env:=ReadTeXGroup(Body,Q,'{','}',False,@Closed);
        if not Closed then begin I:=Q; Continue; end;
        if (Command='end') and (Env='document') and (Header.BeginAt>0) and
           (Depth=0) and (Environments=0) then begin
          Ending:=Copy(Body,I,MaxInt); Break;
        end;
        if ((Env='landscape') or (Env='figure*') or (Env='table*') or
            (Env='multicols') or (Env='multicols*')) and
           (Depth=0) and (Math='') and not Presentation then begin
          { Width changes need their own measure, even beside running text. }
          if (Command='begin') and (Environments=0) then EndPrecedingText
          else if (Command='end') and (Environments=1) then begin
            while (Q<=Length(Body)) and (Body[Q]<=' ') do Inc(Q);
            Emit(Q);
          end;
        end;
        if Env<>'' then
          if Command='begin' then Inc(Environments)
          else if Environments>0 then Dec(Environments);
      end
      else if (Command='[') or (Command='(') then Math:='\'+Command
      else if ((Math='\[') and (Command=']')) or ((Math='\(') and (Command=')')) then Math:='';
      I:=Q; Continue;
    end
    else if C = '{' then Inc(Depth)
    else if C = '}' then begin if Depth>0 then Dec(Depth); end
    else if C = '$' then
    begin
      Env := '$';
      if Copy(Body, I, 2) = '$$' then begin Env := '$$'; Inc(I); end;
      if Math = Env then Math := '' else if Math = '' then Math := Env;
    end
    else if SourceLineEndsAt(Body,I) and not Presentation and (Depth = 0) and (Environments = 0) and (Math = '') then
    begin
      J := I + 1;
      while (J <= Length(Body)) and (Body[J] in [' ', #9]) do Inc(J);
      if (J <= Length(Body)) and (Body[J] in [#10,#13]) then
      begin
        while (J <= Length(Body)) and (Body[J] in [' ', #9, #13, #10]) do Inc(J);
        if not BibliographySetupOnly(Body,Start,J) then Emit(J);
        I := J - 1;
      end;
    end;
    Inc(I);
  end;
  if (Start<=Length(Body)-Length(Ending)) or (Block=0) then Emit(Length(Body)-Length(Ending)+1);
  if Block<Blocks.Count then begin
    while Block<Blocks.Count do Blocks.Delete(Blocks.Count-1);
  end else if (Changed>=0) and (OldHeader=Preamble) and (OldEnding=Ending) then Result:=Changed;
  FSnapshot.Text:=Body; FSnapshot.Header:=Preamble; FSnapshot.Footer:=Ending;
end;

procedure TTeXDocument.Parse(const Source:string);
begin ParseSource(Source,False); end;

function TTeXDocument.ParseFile(const Source:string):Integer;
begin Result:=ParseSource(Source,True); end;

function TTeXDocument.BodyCaretLimit(AtEnd:Boolean):Integer;
var I,N:Integer;
begin
  if AtEnd then
    for I:=Blocks.Count-1 downto 0 do begin
      N:=Length(TrimRight(Blocks[I])); if N>0 then Exit(SourceOffset(I,N));
    end;
  Result:=Length(Preamble);
end;
function TTeXDocument.BodyEnd:Integer;
begin Result:=SourceOffset(Blocks.Count,0); end;

function WordEditRange(const Before,After:string; out First,OldEnd,NewEnd:Integer):Boolean;
const Letters=['a'..'z','A'..'Z','0'..'9',#128..#255];
var P:Integer;
begin
  Result:=False;
  SourceDifference(Before,After,First,OldEnd,NewEnd);
  { A common space may belong to the inserted word. Test the preceding
    token as well, so a control word remains a structural edit. }
  while (First>0) and (Before[First]=' ') do Dec(First);
  if (First=0) or not (Before[First] in Letters) then Exit;
  P:=First;
  while (P>0) and (Before[P] in Letters+['@']) do Dec(P);
  if (P>0) and (Before[P]='\') then Exit;
  for P:=First+1 to OldEnd do if not (Before[P] in Letters+[' ']) then Exit;
  for P:=First+1 to NewEnd do if not (After[P] in Letters+[' ']) then Exit;
  Result:=True;
end;

function TTeXDocument.EditWord(Index:Integer; const Before,After:string):Boolean;
var Start,First,OldEnd,NewEnd:Integer; Text:string;
begin
  Result:=False;
  if (Index<0) or (Index>=Blocks.Count) or not WordEditRange(Before,After,First,OldEnd,NewEnd) then Exit;
  Start:=SourceOffset(Index,0); Text:=Blocks[Index];
  if (First<=Start) or (OldEnd>Start+Length(Text)) then Exit;
  if (Index>0) and (Pos('\label',Blocks[Index-1])>0) and (Copy(TrimLeft(Text),1,1)='{') then Exit;
  if (Pos('\',Text)>0) and ((Pos('\label',Text)>0) or (Pos('\begin',Text)>0) or
     (Pos('\end',Text)>0) or (Pos('\verb',Text)>0) or (Pos('\Verb',Text)>0) or (Pos('\lstinline',Text)>0) or (Pos('\mintinline',Text)>0) or
     (Pos('\if',Text)>0) or (Pos('\def',Text)>0)) then Exit;
  Blocks[Index]:=Copy(After,Start+1,Length(Text)+NewEnd-OldEnd);
  Result:=True;
end;

function TTeXDocument.CachedSource(var Cache:TSourceCache; const Header,Footer:string):string;
begin
  { Navigation, preview and source views share immutable snapshots. }
  if (Cache.Text='') or (Cache.Header<>Header) or (Cache.Footer<>Footer) then begin
    Cache.Text:=SourceWith(Header,Footer); Cache.Header:=Header; Cache.Footer:=Footer;
  end;
  Result:=Cache.Text;
end;
function TTeXDocument.Source:string;
begin Result:=CachedSource(FSnapshot,Preamble,Ending); end;
function TTeXDocument.ProjectSource(const Header,Footer:string):string;
begin
  if (Header='') and (Footer='') then Exit(Source);
  Result:=CachedSource(FProjectSnapshot,Header,Footer);
end;

function TTeXDocument.SourceWith(const Header,Footer:string; First,After:Integer):string;
var I,P:Integer;
begin
  IndexBlocks;
  First:=EnsureRange(First,0,Blocks.Count); After:=EnsureRange(After,First,Blocks.Count);
  SetLength(Result,Length(Header)+(FOffsets[After]-FOffsets[First])+Length(Footer)); P:=1;
  AppendSource(Result,Header,P);
  for I:=First to After-1 do AppendSource(Result,Blocks[I],P);
  AppendSource(Result,Footer,P);
end;
function TTeXDocument.SourceOffset(BlockIndex,LocalOffset:Integer):Integer;
begin
  IndexBlocks; Result:=Length(Preamble)+FOffsets[EnsureRange(BlockIndex,0,Blocks.Count)];
  if (BlockIndex>=0) and (BlockIndex<Blocks.Count) then Inc(Result,Math.EnsureRange(LocalOffset,0,Length(Blocks[BlockIndex])));
end;
procedure TTeXDocument.LocateOffset(Offset:Integer; out BlockIndex,LocalOffset:Integer);
var First,Last,Middle:Integer;
begin
  if Blocks.Count=0 then begin BlockIndex:=-1; LocalOffset:=EnsureRange(Offset,0,Length(Preamble)); Exit; end;
  IndexBlocks; LocalOffset:=Max(0,Offset-Length(Preamble)); First:=0; Last:=Blocks.Count-1;
  while First<Last do begin
    Middle:=(First+Last+1) div 2;
    if FOffsets[Middle]<=LocalOffset then First:=Middle else Last:=Middle-1;
  end;
  BlockIndex:=First; LocalOffset:=EnsureRange(LocalOffset-FOffsets[First],0,Length(Blocks[First]));
end;

function TTeXDocument.PreviewSource: string;
begin
  if PreambleOnly then Exit(Source);
  { Reading previews compile the source without editing markers or decorations. }
  Result:=ParagraphDocument(Preamble,Blocks,-1,'',False);
end;

end.
