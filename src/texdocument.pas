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
    type TBlockDeclarations=record
      Source,Text:string;
      Offset:Integer;
      Packages:TPackageUses;
    end;
  private
    FBlocks:TStringList;
    FHistory:TDocumentHistory;
    FOffsets:array of Integer;
    FIndexed:Boolean;
    FBlockDeclarations:array of TBlockDeclarations;
    FDeclarations:string;
    FDeclarationRevision,FBlockRevision:QWord;
    FDeclarationsIndexed:Boolean;
    FRequiredPackages:TPackageUses;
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
    function EditParagraph(Index:Integer; const Value:string; var Anchor,Caret:Integer):Boolean;
    procedure Parse(const Source: string);
    { Returns the index of a single changed paragraph, or -1. }
    function ParseFile(const Source: string):Integer;
    function EditWord(Index:Integer; const Before,After:string):Boolean;
    function BodyEnd:Integer;
    function BodyCaretLimit(AtEnd:Boolean):Integer;
    function Source: string;
    function SourceWith(const Header,Footer:string; First:Integer=0; After:Integer=MaxInt):string;
    function PreviewSource: string;
    function SourceOffset(BlockIndex,LocalOffset:Integer):Integer;
    function DeclarationOffset(BlockIndex:Integer):Integer;
    function DeclarationsBefore(BlockIndex:Integer):string;
    function DeclarationRevision:QWord;
    procedure LocateOffset(Offset:Integer; out BlockIndex,LocalOffset:Integer);
  end;
function CompilableTeXDocument(const Source:string):Boolean;
function HasTeXDocumentClass(const Source:string):Boolean;
function IsGeneratedTeXCommand(const Command:string):Boolean;
function IsContentsTeXCommand(const Command:string):Boolean;
function TeXCounterSetting(const Source,Name:string; DefaultValue:Integer):Integer;
function IsGeneratedTeXBlock(const Source:string):Boolean;

implementation

uses FormulaRender, TeXMacros, TeXSectioning, BeamerModel, SourceRanges;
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
var I,Size,Position:Integer; Changed:Boolean; BlockText,AllDeclarations:string;
begin
  if FDeclarationsIndexed then Exit;
  SetLength(FBlockDeclarations,FBlocks.Count);
  Size:=0; Changed:=False; FRequiredPackages:=[];
  for I:=0 to High(FBlockDeclarations) do with FBlockDeclarations[I] do begin
    if Source<>FBlocks[I] then begin
      Source:=FBlocks[I]; BlockText:=TeXContextDeclarations(Source,False,True);
      Packages:=ScanPackageUses(Source);
      if BlockText<>Text then begin
        Text:=BlockText; Changed:=True;
      end;
    end;
    Offset:=Size; Inc(Size,Length(Text)); FRequiredPackages:=FRequiredPackages+Packages;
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

function TTeXDocument.EditParagraph(Index:Integer; const Value:string; var Anchor,Caret:Integer):Boolean;
var OldKeys,NewKeys:TStringList; Previous,Text,Updated:string; J,Dummy:Integer;
begin
  Result:=False; Previous:=Blocks[Index]; Blocks[Index]:=Value;
  if (Pos('\label',Previous)=0) or (Pos('\label',Value)=0) then Exit;
  OldKeys:=TStringList.Create; NewKeys:=TStringList.Create;
  try
    ChangedLabels(Previous,Value,OldKeys,NewKeys);
    if OldKeys.Count=0 then Exit;
    Dummy:=0;
    Preamble:=RenameReferenceKeys(Preamble,OldKeys,NewKeys,Dummy);
    Ending:=RenameReferenceKeys(Ending,OldKeys,NewKeys,Dummy);
    for J:=0 to Blocks.Count-1 do begin
      Text:=Blocks[J];
      if J=Index then Updated:=RenameReferenceKeys(Text,OldKeys,NewKeys,Caret,@Anchor)
      else Updated:=RenameReferenceKeys(Text,OldKeys,NewKeys,Dummy);
      if Text<>Updated then Blocks[J]:=Updated;
    end;
    Result:=True;
  finally NewKeys.Free; OldKeys.Free; end;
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
function BibliographySetupOnly(const Source:string):Boolean;
var P:Integer; Command:string;
begin
  Result:=True; P:=1;
  while P<=Length(Source) do begin
    SkipTeXSpace(Source,P); if P>Length(Source) then Break;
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
      if (Length(Old)<>Count) or ((Count>0) and not CompareMem(PChar(Old),@Body[Start],Count)) then begin
        Blocks[Block]:=Copy(Body,Start,Count);
        if Changed=-2 then Changed:=Block else Changed:=-1;
      end;
    end;
    Start:=After; Inc(Block);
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
  Result:=-1; Block:=0; Changed:=-2;
  OldEnding:=Ending; Ending:=''; OldHeader:=Preamble;
  Header:=TeXHeader(Source);
  PreambleOnly:=FullFile and ((Header.ClassAt=0) or (Header.BeginAt=0));
  if PreambleOnly then begin Blocks.Clear; Preamble:=Source; Exit; end;
  Preamble:=Copy(Source,1,Header.Size);
  Body:=Copy(Source,Header.Size+1,MaxInt);
  Presentation:=BeamerSettings(Preamble).Enabled;
  I := 1;
  Start := 1;
  Depth := 0;
  Environments := 0;
  Math := '';
  while I <= Length(Body) do
  begin
    C := Body[I];
    if C = '%' then
    begin
      while (I <= Length(Body)) and (Body[I] <> #10) do Inc(I);
      Continue;
    end;
    if C = '\' then
    begin
      Q:=I; if ReadTeXDefinition(Body,Q) or SkipTeXLiteral(Body,Q) then begin I:=Q; Continue; end;
      if SkipTeXConditional(Body,Q) then begin I:=Q; Continue; end;
      Q:=I; Command:=ReadTeXCommand(Body,Q);
      if (Depth=0) and (Environments=0) and (Math='') then
      begin
        if Presentation and ReadBeamerFrame(Body,I,Frame) then begin
          J:=Frame.After; while (J<=Length(Body)) and (Body[J] in [' ',#9,#10,#13]) do Inc(J);
          Emit(J); I:=J; Continue;
        end;
        J:=GeneratedEnd(Q);
        if (J>0) and not Presentation then begin
          { Generated material is a separate read-only object, even when
            adjacent commands have no blank source line between them. }
          if not BibliographySetupOnly(Copy(Body,Start,I-Start)) then Emit(I);
          Emit(J); I:=J; Continue;
        end;
        J:=HeadingEnd(Q);
        if (J>0) and not Presentation then
        begin
          if Trim(Copy(Body,Start,I-Start))<>'' then Emit(I);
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
    else if (C = #10) and not Presentation and (Depth = 0) and (Environments = 0) and (Math = '') then
    begin
      J := I + 1;
      while (J <= Length(Body)) and (Body[J] in [' ', #9, #13]) do Inc(J);
      if (J <= Length(Body)) and (Body[J] = #10) then
      begin
        while (J <= Length(Body)) and (Body[J] in [' ', #9, #13, #10]) do Inc(J);
        if (Trim(Copy(Body, Start, J - Start)) <> '') and
           not BibliographySetupOnly(Copy(Body,Start,J-Start)) then Emit(J);
        I := J - 1;
      end;
    end;
    Inc(I);
  end;
  if (Start<=Length(Body)-Length(Ending)) or (Block=0) then Emit(Length(Body)-Length(Ending)+1);
  if Block<Blocks.Count then begin
    while Block<Blocks.Count do Blocks.Delete(Blocks.Count-1);
  end else if (Changed>=0) and (OldHeader=Preamble) and (OldEnding=Ending) then Result:=Changed;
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

function TTeXDocument.EditWord(Index:Integer; const Before,After:string):Boolean;
const Letters=['a'..'z','A'..'Z','0'..'9',#128..#255];
var Start,First,OldEnd,NewEnd,P:Integer; Text:string;
begin
  { Only a change inside a plain word can bypass the paragraph scanner.
    TeX syntax, command names and literal or structural fields use ParseFile. }
  Result:=False;
  if (Index<0) or (Index>=Blocks.Count) then Exit;
  Start:=SourceOffset(Index,0); Text:=Blocks[Index];
  SourceDifference(Before,After,First,OldEnd,NewEnd);
  if (First<=Start) or (OldEnd>Start+Length(Text)) or not (Before[First] in Letters) then Exit;
  P:=First;
  while (P>Start) and (Before[P] in Letters+['@']) do Dec(P);
  if (P>Start) and (Before[P]='\') then Exit;
  for P:=First+1 to OldEnd do if not (Before[P] in Letters+[' ']) then Exit;
  for P:=First+1 to NewEnd do if not (After[P] in Letters+[' ']) then Exit;
  if (Index>0) and (Pos('\label',Blocks[Index-1])>0) and (Copy(TrimLeft(Text),1,1)='{') then Exit;
  if (Pos('\',Text)>0) and ((Pos('\label',Text)>0) or (Pos('\begin',Text)>0) or
     (Pos('\end',Text)>0) or (Pos('\verb',Text)>0) or (Pos('\Verb',Text)>0) or (Pos('\lstinline',Text)>0) or (Pos('\mintinline',Text)>0) or
     (Pos('\if',Text)>0) or (Pos('\def',Text)>0)) then Exit;
  Blocks[Index]:=Copy(After,Start+1,Length(Text)+NewEnd-OldEnd);
  Result:=True;
end;

function TTeXDocument.Source: string;
begin Result:=SourceWith(Preamble,Ending); end;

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
