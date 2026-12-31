unit TeXContext;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, SysUtils, Contnrs, TeXDocument, TeXMacros, TeXStyles, TeXBibliography, BibliographyData, TeXSectioning, NativePagination, MathSpacing, TeXLists, TeXTextStyle;
type
  TTheoremInfo=class
    Name,Title,Style,Counter,Within:string;
    Starred:Boolean;
  end;
  TContextMark=class
    Offset,Row:Integer;
    Number,Title,Note,Counter:string;
    BareTag:Boolean;
  end;
  TListMark=class(TContextMark)
    Options:TNativeListOptions;
  end;
  TContextLabel=class
    Number,Title,Kind,Caption:string;
    Offset:Integer;
  end;
  TSourcePage=NativePagination.TSourcePage;
  TSourcePages=NativePagination.TSourcePages;
  TContentsEntry=record
    Offset:Integer;
    Extension,Kind,Title,Number:string;
    Manual:Boolean;
  end;
  TContentsEntries=array of TContentsEntry;
  TTeXContext=class
  private
    FTheorems,FLabels,FAliases,FCitations:TStringList;
    FReferenceNames:TStringList;
    FBibliographyData:TBibliographyData;
    FMarks:TObjectList;
    FContents:TContentsEntries;
    FStyles,FBaseStyles,FParagraphStyles:TTeXStyles;
    FStyleDeclarations,FTextHeader:string;
    FTextRevision:QWord;
    FTextStyle:TTeXTextStyle;
    FBaseRegistry,FPreviewRegistry:TMacroRegistry;
    FPreviewHeader,FPreviewPrefix,FPreviewStyles:string;
    FCounterRegistry:TMacroRegistry;
    FStyleSource,FStyleDirectory,FStyleEngine:string;
    FLoadedSource,FActiveSource,FLoadedDirectory,FLoadedEngine:string;
    FParsedSource:TTeXDocument;
    FHeaderLimit,FProjectStart:Integer;
    FInheritedDeclarations:string;
    FLayoutKey:string;
    FLayoutRevision:QWord;
    FLuaScriptSpace:Integer;
    FScanOffset:Integer;
    FSourcePages:TSourcePages;
    FPageCount:Integer;
    FPageReads:QWord;
    FPageRevision:QWord;
    FSourceFontName:string;
    FSourceFontPixels:Integer;
    FSections,FInitialSections:TSectionState;
    FInitialAlignment:TParagraphAlignmentState;
    FInitialAlignmentKey:QWord;
    FAlignmentEventCount:Integer;
    FAlignmentEvents:array of record Offset:Integer; Alignment:TParagraphAlignmentState; Key:QWord; end;
    FHeadingBodyCount:Integer;
    FHeadingBodies:array of record First,Last:Integer; end;
    FInitialTopSkip:Double;
    FTopSkipEventCount:Integer;
    FTopSkipEvents:array of record Offset:Integer; Points:Double; end;
    FCounterEventCount:Integer;
    FInitialCounters:TDocumentCounterValues;
    FCounterEvents:array of record Offset:Integer; Values:TDocumentCounterValues; Sections:TSectionState; end;
    FNumberRevision:QWord;
    FPageNumbers:array of record Offset,Value,Page,Base:Integer; Style:string; Relative:Boolean; end;
    FCleverCapitalise,FCleverNoAbbrev,FCleverSort,FCleverCompress:Boolean;
    procedure IndexPageNumbers;
    procedure InitializeScriptSpace(const Text:string; HeaderLength:Integer);
    function AlignmentEventAt(Offset:Integer):Integer;
    function HeadingSuppressesIndent(Offset:Integer):Boolean;
    function TopSkipEventAt(Offset:Integer):Integer;
    procedure LoadContext(Source:string; const Directory,Engine:string; Document:TTeXDocument;
      HeaderLimit:Integer=-1; ProjectStart:Integer=-1);
    function ApplyWordEdit(Document:TTeXDocument; const Updated:string):Boolean;
    function MatchesHeader(const Header,Directory,Engine:string):Boolean;
    function LayoutKey(const Declarations:string):string;
    procedure RecordCounters;
    procedure UpdateCounter(const Name:string; Operation:TTeXIntegerOperation; const Operand:string='');
    function CounterNumber(const Name,Within:string; DefaultChapter:Boolean; Depth:Integer=0):string;
    function Advance(const Name,Within:string; DefaultChapter:Boolean=False):string;
    function FindLabel(const Key:string):TContextLabel;
    function DefineLabel(const Key,Number,Title,Kind,Caption:string; Offset:Integer):TContextLabel;
  public
    GeneratedBibliography:string;
    NativePageLayout,DeferNativePages:Boolean;
    NativePageWidth:Integer;
    NativePageMeasurements,NativePageJob:TObject;
    constructor Create;
    destructor Destroy; override;
    function Matches(const Source,Directory,Engine:string; HeaderLimit:Integer=-1):Boolean;
    procedure Load(const Source:string; const Directory:string=''; const Engine:string='pdflatex'); overload;
    procedure LoadParagraph(const Preamble,Text,Directory,Engine:string);
    procedure Load(Document:TTeXDocument; const Directory:string=''; const Engine:string='pdflatex';
      const Header:string=''; const Footer:string=''); overload;
    function SourceDocument:TTeXDocument;
    property Source:string read FLoadedSource;
    property ActiveSource:string read FActiveSource;
    property Contents:TContentsEntries read FContents;
    property StylePreamble:string read FStyleSource;
    property ProjectStart:Integer read FProjectStart;
    function DeclarationsBefore(Document:TTeXDocument; Index:Integer):string;
    property Styles:TTeXStyles read FStyles;
    function ParagraphTextStyle(const Header,Directory,Engine:string; Registry:TMacroRegistry):TTeXTextStyle;
    function ParagraphStyles(const Preamble,Declarations,Directory,Engine:string):TTeXStyles;
    function LoadPreviewRegistry(Target:TMacroRegistry; const Header,Declarations,Directory,Engine:string):string;
    property LayoutRevision:QWord read FLayoutRevision;
    property LuaScriptSpace:Integer read FLuaScriptSpace;
    property Bibliography:TBibliographyData read FBibliographyData;
    property PageRevision:QWord read FPageRevision;
    property SourceFontName:string read FSourceFontName;
    property SourceFontPixels:Integer read FSourceFontPixels;
    procedure SetSourceFont(const Name:string; Pixels:Integer);
    property PageReads:QWord read FPageReads;
    function CounterEventBefore(Offset:Integer):Integer;
    procedure SetNativePages(const Pages:TSourcePages; PageCount:Integer=0);
    function PhysicalPage(Offset:Integer):Integer;
    function PageCounter(Page:Integer; out Numbering:string; Offset:Integer=MaxInt):Integer;
    function NativePage(Offset:Integer):string;
    function NativePageNumber(Offset:Integer; Page:Integer=0):string;
    procedure Invalidate;
    function CounterBefore(const Name:string; Offset:Integer):Integer;
    function SectionStateBefore(Offset:Integer):TSectionState;
    function ParagraphAlignmentAt(Offset:Integer):TParagraphAlignmentState;
    function ParagraphAlignmentKeyAt(Offset:Integer):QWord;
    function PageTopSkipAt(Offset:Integer):Double;
    function PageTopSkipChanges(First,After:Integer):Boolean;
    property TopSkipEventCount:Integer read FTopSkipEventCount;
    function AppendixBefore(Offset:Integer):Boolean;
    function Theorem(const Name:string):TTheoremInfo;
    function Mark(Offset:Integer; Row:Integer=0):TContextMark;
    function Reference(const Key:string; WithName:Boolean=False):string;
    function ReferenceText(const Keys,Command:string):string;
    function Citation(const Keys,Note:string):string;
    function CitationText(const Item:TCitationSource):string;
    procedure LabelNames(Dest:TStrings);
    procedure TheoremNames(Dest:TStrings);
    procedure HeadingNames(Dest:TStrings);
  end;
implementation
uses Math, SHA1, SourceRanges, TeXDimensions, BeamerModel, TeXDocumentMetrics, MathModel, MathCommands;
procedure TTeXContext.SetSourceFont(const Name:string; Pixels:Integer);
begin
  if (FSourceFontName=Name) and (FSourceFontPixels=Pixels) then Exit;
  FSourceFontName:=Name; FSourceFontPixels:=Pixels;
  { Fallback source rows contribute to the page numbers in generated lists. }
  NativePageWidth:=0; FreeAndNil(NativePageJob); FreeAndNil(NativePageMeasurements);
end;
procedure TTeXContext.SetNativePages(const Pages:TSourcePages; PageCount:Integer);
var I:Integer; Same:Boolean;
begin
  if PageCount=0 then for I:=0 to High(Pages) do PageCount:=Max(PageCount,Pages[I].Page);
  Same:=(PageCount=FPageCount) and (Length(Pages)=Length(FSourcePages));
  if Same then for I:=0 to High(Pages) do if (Pages[I].Offset<>FSourcePages[I].Offset) or (Pages[I].Page<>FSourcePages[I].Page) then begin Same:=False; Break; end;
  if Same then Exit;
  FPageCount:=PageCount; FSourcePages:=Copy(Pages); Inc(FPageRevision);
end;
function TTeXContext.PhysicalPage(Offset:Integer):Integer;
var L,R,M:Integer;
begin
  L:=0; R:=Length(FSourcePages);
  while L<R do begin M:=L+(R-L) div 2; if FSourcePages[M].Offset<=Offset then L:=M+1 else R:=M; end;
  if L>0 then Result:=FSourcePages[L-1].Page else Result:=0;
end;
function TTeXContext.NativePage(Offset:Integer):string;
var Page:Integer;
begin
  Inc(FPageReads); Page:=PhysicalPage(Offset);
  if Page>0 then Result:=IntToStr(Page) else Result:='';
end;
procedure TTeXContext.IndexPageNumbers;
var I,Start,Previous:Integer; Numbering:string;
begin
  { Resolve resets once per page map. Printed headers, contents and page
    references share the same numbering, including front and main matter. }
  Start:=1; Previous:=1; Numbering:='arabic';
  for I:=0 to High(FPageNumbers) do with FPageNumbers[I] do begin
    Page:=Max(Start,PhysicalPage(Offset));
    if Relative then Base:=EnsureRange(Int64(Previous)+Page-Start+Value,Low(Integer),High(Integer))
    else Base:=Value;
    if Style='' then Style:=Numbering else Numbering:=Style;
    Start:=Page; Previous:=Base;
  end;
  FNumberRevision:=FPageRevision;
end;
function TTeXContext.PageCounter(Page:Integer; out Numbering:string; Offset:Integer):Integer;
var L,R,M:Integer;
begin
  if FNumberRevision<>FPageRevision then IndexPageNumbers;
  L:=0; R:=Length(FPageNumbers);
  while L<R do begin
    M:=L+(R-L) div 2;
    if (FPageNumbers[M].Offset<=Offset) and (FPageNumbers[M].Page<=Page) then L:=M+1 else R:=M;
  end;
  if L=0 then begin Numbering:='arabic'; Exit(Page); end;
  Numbering:=FPageNumbers[L-1].Style;
  Result:=EnsureRange(Int64(Page)-FPageNumbers[L-1].Page+FPageNumbers[L-1].Base,Low(Integer),High(Integer));
end;
function TTeXContext.NativePageNumber(Offset:Integer; Page:Integer):string;
var Style:string; Value:Integer;
begin
  Inc(FPageReads);
  if Page=0 then Page:=PhysicalPage(Offset);
  if Page=0 then Exit('');
  Value:=PageCounter(Page,Style,Offset);
  Result:=FormatTeXCounter(Value,Style);
end;
procedure TTeXContext.RecordCounters;
var I,N:Integer; Values:TDocumentCounterValues; Same:Boolean;
begin
  Values:=FCounterRegistry.DocumentCounterValues; N:=FCounterEventCount; Same:=N>0;
  if Same then begin
    Same:=(FCounterEvents[N-1].Sections.NumberDepth=FSections.NumberDepth) and
      (FCounterEvents[N-1].Sections.MainMatter=FSections.MainMatter) and
      (FCounterEvents[N-1].Sections.Appendix=FSections.Appendix);
    for I:=0 to High(SectionNames) do Same:=Same and (FCounterEvents[N-1].Sections.Values[I]=FSections.Values[I]);
    Same:=Same and CompareMem(@Values,@FCounterEvents[N-1].Values,SizeOf(Values));
  end;
  if Same then Exit;
  if N=Length(FCounterEvents) then SetLength(FCounterEvents,Max(32,N*2));
  Inc(FCounterEventCount); FCounterEvents[N].Offset:=FScanOffset;
  FCounterEvents[N].Sections:=FSections;
  FCounterEvents[N].Values:=Values;
end;
function TTeXContext.CounterEventBefore(Offset:Integer):Integer;
var First,Last,Middle:Integer;
begin
  { Load scans source forwards, including equation endings. Definitions and
    imported styles do not insert events from another source. Find the last
    event strictly before the paragraph, preserving exact-boundary behavior. }
  First:=0; Last:=FCounterEventCount;
  while First<Last do begin
    Middle:=First+(Last-First) div 2;
    if FCounterEvents[Middle].Offset<Offset then First:=Middle+1 else Last:=Middle;
  end;
  Result:=First-1;
end;
function TTeXContext.AppendixBefore(Offset:Integer):Boolean;
begin Result:=SectionStateBefore(Offset).Appendix; end;
function TTeXContext.SectionStateBefore(Offset:Integer):TSectionState;
var I:Integer;
begin
  I:=CounterEventBefore(Offset); Result:=FInitialSections;
  if I>=0 then Result:=FCounterEvents[I].Sections;
end;
function TTeXContext.AlignmentEventAt(Offset:Integer):Integer;
var L,R,M:Integer;
begin
  L:=0; R:=FAlignmentEventCount;
  while L<R do begin
    M:=L+(R-L) div 2;
    if FAlignmentEvents[M].Offset<=Offset then L:=M+1 else R:=M;
  end;
  Result:=L-1;
end;
function TTeXContext.HeadingSuppressesIndent(Offset:Integer):Boolean;
var L,R,M:Integer;
begin
  L:=0; R:=FHeadingBodyCount;
  while L<R do begin
    M:=L+(R-L) div 2;
    if FHeadingBodies[M].First<=Offset then L:=M+1 else R:=M;
  end;
  Result:=(L>0) and (Offset<=FHeadingBodies[L-1].Last);
end;
function TTeXContext.ParagraphAlignmentAt(Offset:Integer):TParagraphAlignmentState;
var I:Integer;
begin
  I:=AlignmentEventAt(Offset);
  if I<0 then Result:=FInitialAlignment else Result:=FAlignmentEvents[I].Alignment;
  Result.SuppressIndent:=HeadingSuppressesIndent(Offset);
end;
function TTeXContext.ParagraphAlignmentKeyAt(Offset:Integer):QWord;
var I:Integer;
begin
  I:=AlignmentEventAt(Offset);
  if I<0 then Result:=FInitialAlignmentKey else Result:=FAlignmentEvents[I].Key;
  if HeadingSuppressesIndent(Offset) then Result:=Result xor QWord($8000000000000000);
end;
function TTeXContext.TopSkipEventAt(Offset:Integer):Integer;
var L,R,M:Integer;
begin
  L:=0; R:=FTopSkipEventCount;
  while L<R do begin
    M:=L+(R-L) div 2;
    if FTopSkipEvents[M].Offset<=Offset then L:=M+1 else R:=M;
  end;
  Result:=L-1;
end;
function TTeXContext.PageTopSkipAt(Offset:Integer):Double;
var I:Integer;
begin
  I:=TopSkipEventAt(Offset);
  if I<0 then Result:=FInitialTopSkip else Result:=FTopSkipEvents[I].Points;
end;
function TTeXContext.PageTopSkipChanges(First,After:Integer):Boolean;
begin
  Result:=(FTopSkipEventCount>0) and (TopSkipEventAt(After)>TopSkipEventAt(First));
end;
function TTeXContext.CounterBefore(const Name:string; Offset:Integer):Integer;
var I,J:Integer; Sections:TSectionState;
begin
  J:=SectionIndex(Name);
  if J>=0 then begin Sections:=SectionStateBefore(Offset); Exit(Sections.Values[J]); end;
  J:=DocumentCounterIndex(Name); if J<0 then Exit(0);
  I:=CounterEventBefore(Offset);
  if I>=0 then Result:=FCounterEvents[I].Values[J] else Result:=FInitialCounters[J];
end;
constructor TTeXContext.Create;
begin
  FProjectStart:=-1; FInitialTopSkip:=10;
  FInitialAlignment:=DefaultParagraphAlignment;
  FInitialAlignmentKey:=ParagraphAlignmentKey(FInitialAlignment);
  FAliases:=TStringList.Create; FTheorems:=TStringList.Create;
  FLabels:=TStringList.Create; FMarks:=TObjectList.Create(True); FCitations:=TStringList.Create;
  FLabels.CaseSensitive:=True; FLabels.UseLocale:=False; FLabels.Sorted:=True; FLabels.OwnsObjects:=True;
  FCitations.CaseSensitive:=True;
  FReferenceNames:=TStringList.Create; FReferenceNames.CaseSensitive:=True;
  FBibliographyData:=TBibliographyData.Create;
  FStyles:=TTeXStyles.Create; FBaseStyles:=TTeXStyles.Create;
end;
destructor TTeXContext.Destroy;
var I:Integer;
begin
  NativePageJob.Free; FParsedSource.Free;
  for I:=0 to FTheorems.Count-1 do FTheorems.Objects[I].Free;
  FBaseRegistry.Free; FPreviewRegistry.Free;
  FParagraphStyles.Free; FStyles.Free; FBaseStyles.Free;
  NativePageMeasurements.Free;
  FReferenceNames.Free;
  FBibliographyData.Free;
  FCitations.Free; FAliases.Free; FTheorems.Free; FLabels.Free; FMarks.Free; inherited Destroy;
end;
procedure TTeXContext.Invalidate;
begin
  FProjectStart:=-1; FInheritedDeclarations:='';
  FPreviewHeader:=''; FPreviewPrefix:=''; FPreviewStyles:=''; FreeAndNil(FPreviewRegistry);
  FTextRevision:=0; FTextHeader:='';
  FLoadedSource:=''; FActiveSource:=''; FContents:=nil; FStyleSource:=''; NativePageWidth:=0;
  FreeAndNil(NativePageJob); FreeAndNil(FParsedSource); FreeAndNil(NativePageMeasurements); Inc(FLayoutRevision);
end;
function TTeXContext.SourceDocument:TTeXDocument;
begin
  { Borrowed by pagination and generated links until the next load. }
  if FParsedSource=nil then begin
    FParsedSource:=TTeXDocument.Create;
    try FParsedSource.ParseFile(FLoadedSource); except FreeAndNil(FParsedSource); raise; end;
  end;
  Result:=FParsedSource;
end;
function TTeXContext.MatchesHeader(const Header,Directory,Engine:string):Boolean;
var N:Integer;
begin
  { Conditional branches are masked in the parsed preamble. Both that
    view and its original source describe the same active definitions. }
  N:=Length(FStyleSource);
  Result:=(N>0) and (Length(Header)>=N) and (FStyleDirectory=Directory) and (FStyleEngine=Engine) and
    (CompareMem(Pointer(Header),Pointer(FStyleSource),N) or
     ((Length(FLoadedSource)>=N) and CompareMem(Pointer(Header),Pointer(FLoadedSource),N)));
end;
function TTeXContext.LoadPreviewRegistry(Target:TMacroRegistry; const Header,Declarations,Directory,Engine:string):string;
var N:Integer; Extra:string;
begin
  N:=Length(FStyleSource);
  if not MatchesHeader(Header,Directory,Engine) then begin
    Target.Load(Header+Declarations,Directory,Engine);
    Exit(TeXContextDeclarations(Declarations));
  end;
  { A block's declaration stream ends on a complete TeX statement.
    Extend the previous prefix while moving forward. Earlier or changed
    prefixes start again at the immutable preamble. }
  if (FPreviewHeader=Header) and (Length(FPreviewPrefix)<=Length(Declarations)) and
     ((FPreviewPrefix='') or (FPreviewPrefix=Declarations) or
      ((FPreviewPrefix[Length(FPreviewPrefix)] in [#10,#13]) and
       CompareMem(Pointer(Declarations),Pointer(FPreviewPrefix),Length(FPreviewPrefix)))) then begin
    Target.Assign(FPreviewRegistry);
    if Length(Declarations)=Length(FPreviewPrefix) then Exit(FPreviewStyles);
    Extra:=Copy(Declarations,Length(FPreviewPrefix)+1,MaxInt);
    Target.ApplyBody(Extra,Directory,0);
    Result:=FPreviewStyles+TeXContextDeclarations(Extra);
  end else begin
    Target.Assign(FBaseRegistry);
    Target.ApplyBody(Header+Declarations,Directory,N);
    Result:=TeXContextDeclarations(Declarations);
  end;
  if Length(Header)+Length(Declarations)<=65536 then begin
    if FPreviewRegistry=nil then FPreviewRegistry:=TMacroRegistry.Create;
    FPreviewRegistry.Assign(Target); FPreviewHeader:=Header;
    FPreviewPrefix:=Declarations; FPreviewStyles:=Result;
  end;
end;
function TTeXContext.ParagraphTextStyle(const Header,Directory,Engine:string; Registry:TMacroRegistry):TTeXTextStyle;
begin
  if (Registry=nil) or (Directory<>FStyleDirectory) or (Engine<>FStyleEngine) then
    Exit(InitialTextStyle(Header,Directory,Engine,Registry));
  if (FTextRevision=0) or (FTextRevision<>Registry.Revision) or (FTextHeader<>Header) then begin
    FTextStyle:=InitialTextStyle(Header,Directory,Engine,Registry);
    FTextRevision:=Registry.Revision; FTextHeader:=Header;
  end;
  Result:=FTextStyle;
end;
function TTeXContext.ParagraphStyles(const Preamble,Declarations,Directory,Engine:string):TTeXStyles;
begin
  if (Length(Preamble)<>Length(FStyleSource)) or not MatchesHeader(Preamble,Directory,Engine) then Exit(nil);
  if Declarations='' then Exit(FBaseStyles);
  { Adjacent paragraphs share the preamble and usually the same local
    declarations. Replay only those declarations, never later body styles. }
  if FParagraphStyles=nil then FParagraphStyles:=TTeXStyles.Create;
  if FStyleDeclarations<>Declarations then begin
    FStyleDeclarations:='';
    FParagraphStyles.Assign(FBaseStyles,True);
    FParagraphStyles.Apply(Declarations,True);
    FStyleDeclarations:=Declarations;
  end;
  Result:=FParagraphStyles;
end;
function TTeXContext.Citation(const Keys,Note:string):string;
var Names:TStringList; I:Integer; Value:string;
begin
  Result:=''; Names:=TStringList.Create;
  try
    Names.Delimiter:=','; Names.StrictDelimiter:=True; Names.DelimitedText:=Keys;
    for I:=0 to Names.Count-1 do begin
      Value:=FCitations.Values[Trim(Names[I])]; if Value='' then Value:=Trim(Names[I]);
      if Result<>'' then Result:=Result+', '; Result:=Result+Value;
    end;
    if Note<>'' then begin if Result<>'' then Result:=Result+', '; Result:=Result+Note; end;
    Result:='['+Result+']';
  finally Names.Free; end;
end;
function TTeXContext.CitationText(const Item:TCitationSource):string;
begin
  Result:=FBibliographyData.Citation(Item.Keys,Item.Command,Item.PreNote,Item.PostNote,FCitations);
  if Result='' then begin Result:=Citation(Item.Keys,Item.PostNote); if Item.PreNote<>'' then Result:=Item.PreNote+' '+Result; end;
end;
function TTeXContext.Theorem(const Name:string):TTheoremInfo;
var I:Integer;
begin Result:=nil; I:=FTheorems.IndexOf(Name); if I>=0 then Result:=TTheoremInfo(FTheorems.Objects[I]); end;
function CompareContextMarks(A,B:Pointer):Integer;
var Left,Right:TContextMark;
begin
  Left:=TContextMark(A); Right:=TContextMark(B);
  if Left.Offset<Right.Offset then Exit(-1);
  if Left.Offset>Right.Offset then Exit(1);
  if Left.Row<Right.Row then Exit(-1);
  Result:=Ord(Left.Row>Right.Row);
end;
function TTeXContext.Mark(Offset:Integer; Row:Integer):TContextMark;
var First,Last,Middle:Integer; Item:TContextMark;
begin
  Result:=nil; First:=0; Last:=FMarks.Count;
  while First<Last do begin
    Middle:=First+(Last-First) div 2; Item:=TContextMark(FMarks[Middle]);
    if (Item.Offset<Offset) or ((Item.Offset=Offset) and (Item.Row<Row)) then First:=Middle+1
    else Last:=Middle;
  end;
  if First<FMarks.Count then begin
    Item:=TContextMark(FMarks[First]);
    if (Item.Offset=Offset) and (Item.Row=Row) then Result:=Item;
  end;
end;
function TTeXContext.Reference(const Key:string; WithName:Boolean):string;
var Item:TContextLabel;
begin
  Item:=FindLabel(Key); Result:='??'; if Item=nil then Exit;
  if Item.Number<>'' then Result:=Item.Number;
  if WithName and (Item.Title<>'') then Result:=Item.Title+' '+Result;
end;
function TTeXContext.FindLabel(const Key:string):TContextLabel;
var I:Integer;
begin
  Result:=nil; if FLabels.Find(Key,I) then Result:=TContextLabel(FLabels.Objects[I]);
end;
function TTeXContext.DefineLabel(const Key,Number,Title,Kind,Caption:string; Offset:Integer):TContextLabel;
begin
  if Key='' then Exit(nil);
  Result:=FindLabel(Key);
  if Result=nil then begin Result:=TContextLabel.Create; FLabels.AddObject(Key,Result); end;
  Result.Number:=Number; Result.Title:=Title; Result.Kind:=Kind; Result.Caption:=ReferenceTitle(Caption); Result.Offset:=Offset;
end;
function CompareLabelPosition(List:TStringList; I,J:Integer):Integer;
var A,B:TContextLabel;
begin
  A:=TContextLabel(List.Objects[I]); B:=TContextLabel(List.Objects[J]);
  if A=nil then Exit(Ord(B<>nil));
  if B=nil then Exit(-1);
  Result:=A.Offset-B.Offset;
end;
function TTeXContext.ReferenceText(const Keys,Command:string):string;
var Parts,Types,Numbers:TStringList; I,J,Finish,P:Integer; Kind,Group,Value,Key:string;
    Flags:TReferenceFlags; Range,PageRefs:Boolean; Item:TContextLabel;
  function PageNumber(Item:TContextLabel; const Key:string):string;
  begin
    Result:='??';
    if Item<>nil then begin
      if NativePage(Item.Offset)<>'' then Result:=NativePageNumber(Item.Offset);
    end else if (Key='LastPage') and (FCounterRegistry<>nil) and
      (FCounterRegistry.HasImport('lastpage.sty') or FCounterRegistry.HasImport('pageslts.sty')) then begin
      Inc(FPageReads);
      if FPageCount>0 then Result:=NativePageNumber(Length(FLoadedSource),FPageCount);
    end;
  end;
  function ReferenceKind(LabelInfo:TContextLabel):string;
  begin
    if PageRefs then Exit('page');
    if LabelInfo=nil then Exit('');
    Result:=LabelInfo.Kind;
    if (FReferenceNames.Count>0) and ((FReferenceNames.IndexOfName(Result+':one')>=0) or
      (FReferenceNames.IndexOfName(Result+':capital-one')>=0)) then Exit;
    case Result of
      'subsection','subsubsection':Result:='section';
      'subfigure':Result:='figure';
      'subtable':Result:='table';
      'enumi','enumii','enumiii','enumiv':Result:='item';
    end;
  end;
  function NumberText(LabelInfo:TContextLabel; const Key:string):string;
  begin
    if PageRefs then Exit(PageNumber(LabelInfo,Key));
    if (LabelInfo=nil) or (LabelInfo.Number='') then Exit('??');
    Result:=LabelInfo.Number;
  end;
  function PrintedNumber(const Raw:string):string;
  begin
    Result:=Raw;
    if (Kind='equation') and (Raw<>'??') then Result:='('+Raw+')';
  end;
  function Named(const Text:string; Many:Boolean):string;
  var Suffix:string; Full:Boolean;
  begin
    if rfNumberOnly in Flags then Exit(Text);
    if Kind='' then Exit('??');
    Full:=(rfCapital in Flags) or (rfLower in Flags);
    if Many then Suffix:='many' else Suffix:='one';
    Result:='';
    if FReferenceNames.Count>0 then begin
      if Full then Result:=FReferenceNames.Values[Kind+':capital-'+Suffix];
      if Result='' then Result:=FReferenceNames.Values[Kind+':'+Suffix];
    end;
    if Result='' then begin
      Result:=Kind;
      if Many then begin
        if Kind='appendix' then Result:='appendices' else Result:=Kind+'s';
      end;
      if not Full and not FCleverNoAbbrev and ((Kind='equation') or (Kind='figure')) then begin
        if Kind='equation' then Result:='eq' else Result:='fig';
        if Many then Result:=Result+'s';
        Result:=Result+'.';
      end;
      if FCleverCapitalise and (Result<>'') then Result[1]:=UpCase(Result[1]);
    end;
    if rfLower in Flags then Result:=LowerCase(Result)
    else if Full and (Result<>'') then Result[1]:=UpCase(Result[1]);
    if not (rfNameOnly in Flags) then Result:=Result+' '+Text;
  end;
  function Consecutive(const A,B:string):Boolean;
  var P,Q,Left,Right:Integer;
  begin
    P:=LastDelimiter('.',A); Q:=LastDelimiter('.',B);
    Result:=(Copy(A,1,P)=Copy(B,1,Q)) and TryStrToInt(Copy(A,P+1,MaxInt),Left) and
      TryStrToInt(Copy(B,Q+1,MaxInt),Right) and (Int64(Right)=Int64(Left)+1);
  end;
begin
  case Command of
    'eqref':Exit('('+Reference(Keys)+')');
    'autoref':Exit(Reference(Keys,True));
    'nameref':begin
      Item:=FindLabel(Keys); if Item<>nil then Exit(Item.Caption);
      Exit('??');
    end;
    'pageref':Exit(PageNumber(FindLabel(Keys),Keys));
    'ref','vref':Exit(Reference(Keys));
  end;
  Flags:=ReferenceFlags(Command); PageRefs:=rfPage in Flags; Range:=rfRange in Flags;
  if not Range and (not (rfList in Flags) or (Pos(',',Keys)=0)) then begin
    Key:=Trim(Keys); Item:=FindLabel(Key); Kind:=ReferenceKind(Item);
    Exit(Named(PrintedNumber(NumberText(Item,Key)),rfPlural in Flags));
  end;
  Parts:=TStringList.Create; Types:=TStringList.Create; Numbers:=TStringList.Create;
  try
    P:=1;
    while P<=Length(Keys) do begin
      Key:=NextTeXListItem(Keys,P); Item:=FindLabel(Key); Parts.AddObject(Key,Item);
      Kind:=ReferenceKind(Item);
      if Types.IndexOf(Kind)<0 then Types.Add(Kind);
    end;
    if FCleverSort and not Range then Parts.CustomSort(@CompareLabelPosition);
    Result:='';
    for I:=0 to Types.Count-1 do begin
      Kind:=Types[I]; Numbers.Clear;
      for J:=0 to Parts.Count-1 do begin
        Item:=TContextLabel(Parts.Objects[J]);
        if (Types.Count>1) and (ReferenceKind(Item)<>Kind) then Continue;
        Value:=NumberText(Item,Parts[J]);
        if not Range and FCleverCompress and (Numbers.Count>0) and (Value<>'??') and
          (Numbers[Numbers.Count-1]=Value) then Continue;
        Numbers.Add(Value);
      end;
      Group:=''; J:=0;
      while J<Numbers.Count do begin
        Finish:=J;
        if Range then Finish:=Numbers.Count-1
        else if FCleverCompress then
          while (Finish+1<Numbers.Count) and Consecutive(Numbers[Finish],Numbers[Finish+1]) do Inc(Finish);
        Value:=PrintedNumber(Numbers[J]);
        if Range or (Finish-J>=2) then Value:=Value+' to '+PrintedNumber(Numbers[Finish])
        else Finish:=J;
        if J>0 then begin if Finish=Numbers.Count-1 then Group:=Group+' and ' else Group:=Group+', '; end;
        Group:=Group+Value; J:=Finish+1;
      end;
      if I>0 then begin
        if Types.Count>2 then Result:=Result+',';
        if I=Types.Count-1 then Result:=Result+' and ' else Result:=Result+' ';
      end;
      Result:=Result+Named(Group,Numbers.Count>1);
    end;
    if Result='' then Result:='??';
  finally Numbers.Free; Types.Free; Parts.Free; end;
end;
procedure TTeXContext.LabelNames(Dest:TStrings);
var I:Integer;
begin Dest.Clear; for I:=0 to FLabels.Count-1 do Dest.Add(FLabels[I]); end;
procedure TTeXContext.HeadingNames(Dest:TStrings);
begin
  if FBaseRegistry=nil then Dest.Clear else FBaseRegistry.HeadingNames(Dest);
end;
procedure TTeXContext.TheoremNames(Dest:TStrings);
var I:Integer;
begin Dest.Clear; for I:=0 to FTheorems.Count-1 do Dest.Add(FTheorems[I]); end;
procedure TTeXContext.UpdateCounter(const Name:string; Operation:TTeXIntegerOperation; const Operand:string);
var Assignment:TTeXRegisterAssignment;
begin
  Assignment:=Default(TTeXRegisterAssignment); Assignment.Name:='c@'+Name;
  Assignment.Operation:=Operation; Assignment.Operand:=Operand; FCounterRegistry.ApplyRegister(Assignment);
end;
function TTeXContext.CounterNumber(const Name,Within:string; DefaultChapter:Boolean; Depth:Integer):string;
var Prefix:string; Info:TTheoremInfo;
begin
  if SectionIndex(Name)>=0 then Exit(FStyles.HeadingNumber(FSections,Name));
  if Name='mpfootnote' then Result:=FormatTeXCounter(FCounterRegistry.CounterValue(Name),'alph')
  else Result:=IntToStr(FCounterRegistry.CounterValue(Name));
  if (Within<>'') and (Depth<16) and not (DefaultChapter and (FSections.Values[1]<=0)) then begin
    Info:=Theorem(Within);
    if (Info<>nil) and (Info.Counter=Within) then Prefix:=CounterNumber(Within,Info.Within,False,Depth+1)
    else Prefix:=CounterNumber(Within,'',False,Depth+1);
    Result:=Prefix+'.'+Result;
  end;
  Result:=FCounterRegistry.CounterRepresentation(Name,Result);
end;
function TTeXContext.Advance(const Name,Within:string; DefaultChapter:Boolean):string;
begin
  if not FCounterRegistry.IsDefined('c@'+Name) then UpdateCounter(Name,ioDeclare);
  UpdateCounter(Name,ioStep);
  Result:=CounterNumber(Name,Within,DefaultChapter);
end;
procedure TTeXContext.InitializeScriptSpace(const Text:string; HeaderLength:Integer);
var First:TMathSpans; Scope:TMacroRegistry; Prefix:string;
begin
  { LuaTeX initializes space_after_script for all styles on the first
    math conversion. Later changes to the legacy register leave it intact. }
  FLuaScriptSpace:=FBaseRegistry.Lengths.Values[lmScriptSpace];
  if (FStyleEngine<>'lualatex') or (Pos('\scriptspace',Text,HeaderLength+1)=0) then Exit;
  First:=FindMath(Text,HeaderLength+1,True); if Length(First)=0 then Exit;
  Prefix:=Copy(Text,HeaderLength+1,First[0].First-HeaderLength-1);
  if Pos('\scriptspace',Prefix)=0 then Exit;
  Scope:=FBaseRegistry.Clone;
  try
    Scope.ApplyBody(TeXContextDeclarations(Prefix,True,True),FStyleDirectory,0);
    FLuaScriptSpace:=Scope.Lengths.Values[lmScriptSpace];
  finally Scope.Free; end;
end;

function TTeXContext.DeclarationsBefore(Document:TTeXDocument; Index:Integer):string;
begin Result:=FInheritedDeclarations+Document.DeclarationsBefore(Index); end;

function TTeXContext.ApplyWordEdit(Document:TTeXDocument; const Updated:string):Boolean;
var First,OldEnd,NewEnd,Index,Offset,I,P,Delta,Base:Integer; Text,Command:string;
  procedure Shift(var Position:Integer); inline;
  begin if Position>=OldEnd then Inc(Position,Delta); end;
begin
  Result:=False;
  if Document.PreambleOnly or (FBaseRegistry=nil) or
     (FBaseRegistry.ShortVerbs*[' ','a'..'z','A'..'Z','0'..'9',#128..#255]<>[]) or
     ((FProjectStart<0) and (Length(Document.Preamble)<>Length(FStyleSource))) or
     (Length(FLoadedSource)<>Length(FActiveSource)) or
     not WordEditRange(FLoadedSource,Updated,First,OldEnd,NewEnd) then Exit;
  Base:=0;
  if FProjectStart>=0 then begin
    if (First<=FProjectStart) or (FProjectStart<Length(FStyleSource)) then Exit;
    Base:=FProjectStart-Length(Document.Preamble);
  end;
  Document.LocateOffset(First-Base,Index,Offset);
  if (Index<0) or (Offset=0) or (NewEnd>Document.BodyEnd+Base) then Exit;
  Text:=Document.Blocks[Index];
  if (NewEnd>First-Offset+Length(Text)) or
     not CompareMem(PChar(FActiveSource)+First-Offset,PChar(FLoadedSource)+First-Offset,Offset+OldEnd-First) then Exit;

  { A word in a heading, tag, definition or conditional can affect distant
    paragraphs. Reuse the index only in prose and ordinary inline math. }
  P:=1;
  while (P<=Offset) and (Text[P]<=#32) do Inc(P);
  if (Index>0) and (P<=Offset) and (Text[P] in ['{','[']) and (Pos('\',Document.Blocks[Index-1])>0) then Exit;
  while P<=Offset do begin
    if Text[P]<>'\' then begin Inc(P); Continue; end;
    Command:=ReadTeXCommand(Text,P);
    if P>Offset then Exit;
    case Command of
      '(',')','[',']',',',';','!',' ','%','&','_','{','}','TeX','LaTeX','LaTeXe','frac','dfrac','tfrac',
      'sqrt','binom','left','right','text','mathrm','mathbf','mathit','mathbb','mathcal':Continue;
    end;
    if not (IsTextFormat(Command) or IsNamedMathOperator(Command) or (SymbolDisplay(Command)<>'')) then Exit;
  end;
  Delta:=NewEnd-OldEnd;
  if not FBibliographyData.ShiftCitations(FLoadedDirectory,OldEnd,Delta) then Exit;
  if FActiveSource=FLoadedSource then FActiveSource:=Updated
  else FActiveSource:=ReplaceSourceRange(FActiveSource,First,OldEnd,Copy(Updated,First+1,NewEnd-First));
  if Delta<>0 then begin
    for I:=0 to FMarks.Count-1 do Shift(TContextMark(FMarks[I]).Offset);
    for I:=0 to FLabels.Count-1 do Shift(TContextLabel(FLabels.Objects[I]).Offset);
    for I:=0 to High(FContents) do Shift(FContents[I].Offset);
    for I:=0 to High(FPageNumbers) do Shift(FPageNumbers[I].Offset);
    if NativePageLayout then for I:=0 to High(FSourcePages) do begin
      if (FSourcePages[I].Offset>First) and (FSourcePages[I].Offset<OldEnd) then begin
        FSourcePages:=nil; FPageCount:=0; Break;
      end;
      Shift(FSourcePages[I].Offset);
    end;
    for I:=0 to FCounterEventCount-1 do Shift(FCounterEvents[I].Offset);
    for I:=0 to FAlignmentEventCount-1 do Shift(FAlignmentEvents[I].Offset);
    for I:=0 to FTopSkipEventCount-1 do Shift(FTopSkipEvents[I].Offset);
    for I:=0 to FHeadingBodyCount-1 do begin
      Shift(FHeadingBodies[I].First); Shift(FHeadingBodies[I].Last);
    end;
  end;
  Result:=True;
end;
function TTeXContext.Matches(const Source,Directory,Engine:string; HeaderLimit:Integer):Boolean;
begin
  Result:=(Source<>'') and (Source=FLoadedSource) and (Directory=FLoadedDirectory) and
    (Engine=FLoadedEngine) and (HeaderLimit=FHeaderLimit);
end;
procedure TTeXContext.Load(const Source:string; const Directory,Engine:string);
begin LoadContext(Source,Directory,Engine,nil); end;
procedure TTeXContext.Load(Document:TTeXDocument; const Directory,Engine,Header,Footer:string);
begin
  if (Header='') and (Footer='') then LoadContext(Document.Source,Directory,Engine,Document)
  else LoadContext(Document.ProjectSource(Header,Footer),Directory,Engine,Document,-1,Length(Header));
end;
procedure TTeXContext.LoadParagraph(const Preamble,Text,Directory,Engine:string);
begin LoadContext(Preamble+Text,Directory,Engine,nil,Length(Preamble)); end;
procedure TTeXContext.LoadContext(Source:string; const Directory,Engine:string; Document:TTeXDocument; HeaderLimit,ProjectStart:Integer);
type TCurrentReference=record Number,Title,Kind,Caption:string; end;
     TFrame=record
       OuterReference:TCurrentReference;
       Env,Tag,ParentPrefix:string;
       Pending:array of TContextLabel;
       Start,Row,RowStart,ParentNumber:Integer;
       Kind:TEquationKind;
       Suppressed,HasTag,BareTag:Boolean;
     end;
     TAlignmentScope=record
       Closing,Environment:string;
       Alignment:TParagraphAlignmentState; TextStyle:TTeXTextStyle; TopSkip:Double;
       Reference:TCurrentReference;
     end;
var Header:TTeXHeader; TheoremArgs:TTeXTheoremArguments; P,A,Q,I,J,N,Level,HeaderLength,FrameAfter:Integer; Cmd,Name,Title,Style,Shared,Within,Value,EquationWithin,Preamble,NewKey,ListSettings:string;
    Current:TCurrentReference; Lists:TListCounters;
    T:TTheoremInfo; M:TContextMark; Frames:array of TFrame; Top:Integer; SubPrefix:string;
    Star,DefaultEquationChapter,DefaultChapter:Boolean; ShortVerbs:TSysCharSet;
    Presentation,Reused:Boolean; SlideFrame:TBeamerFrame;
    TrackAlignment,TrackSkips,TrackPenalties,TrackTopSkip,TrackLengths,TrackSkipStyle:Boolean;
    TrackParskip,ParskipLoaded,TrackCTeX,CTeXLoaded:Boolean;
    ClassPackageOptions,PassedParskipOptions,PassedCTeXOptions,CTeXIndent:string;
    AlignmentDepth:Integer; Alignment,NextAlignment:TParagraphAlignmentState; Mode:TParagraphAlignment;
    AlignmentScopes:array of TAlignmentScope;
    SkipAssignment:TParagraphSkipAssignment; SkipStyle:TTeXTextStyle;
    PenaltyKind:TTeXPenaltyKind; PagePenalty:Integer;
    CounterAssignment:TTeXRegisterAssignment;
    TrackReferenceScopes:Boolean;
    TopSkip,NextTopSkip:Double; LengthAssignment:TLayoutLengthAssignment; TopSkipGlue:TTeXGlue;
    LayoutLengths:TLengthContext;
    ContentsCount:Integer; Unclosed:TUnclosedTests;
    ShortTitle:string;
  procedure ReadCaption;
  var Short:Boolean;
  begin
    Star:=(P<=Length(Source)) and (Source[P]='*'); if Star then Inc(P);
    if Cmd='captionof' then Name:=ReadTeXGroup(Source,P,'{','}');
    SkipTeXSpace(Source,P); Short:=(P<=Length(Source)) and (Source[P]='[');
    if Short then ShortTitle:=ReadTeXGroup(Source,P,'[',']');
    Value:=ReadTeXGroup(Source,P,'{','}'); if not Short then ShortTitle:=Value;
  end;
  procedure AddContents(const Ext,Kind,Number:string; Manual:Boolean=False);
  begin
    if A<HeaderLength then Exit;
    if Length(FContents)=ContentsCount then SetLength(FContents,ContentsCount*2+16);
    FContents[ContentsCount].Offset:=A;
    FContents[ContentsCount].Extension:=Ext; FContents[ContentsCount].Kind:=Kind;
    FContents[ContentsCount].Title:=ShortTitle; FContents[ContentsCount].Number:=Number;
    FContents[ContentsCount].Manual:=Manual; Inc(ContentsCount);
  end;
  procedure ChangeAlignment(const Next:TParagraphAlignmentState);
  var Index:Integer;
  begin
    if (Next.Mode=Alignment.Mode) and CompareMem(@Next.Skips,@Alignment.Skips,SizeOf(Next.Skips)) and
      CompareMem(@Next.Penalties,@Alignment.Penalties,SizeOf(Next.Penalties)) and
      CompareMem(@Next.Lengths,@Alignment.Lengths,SizeOf(Next.Lengths)) then Exit;
    Alignment:=Next; Index:=FAlignmentEventCount;
    if Index=Length(FAlignmentEvents) then SetLength(FAlignmentEvents,Max(16,Index*2));
    FAlignmentEvents[Index].Offset:=P-1;
    FAlignmentEvents[Index].Alignment:=Alignment;
    FAlignmentEvents[Index].Key:=ParagraphAlignmentKey(Alignment); Inc(FAlignmentEventCount);
  end;
  procedure RecordParagraphLengths;
  begin
    NextAlignment:=Alignment; NextAlignment.Lengths:=SkipStyle.Lengths;
    ChangeAlignment(NextAlignment);
  end;
  procedure RecordHeadingBody(const Command:string; Starred:Boolean);
  var Heading:THeadingFormat; After:Integer;
  begin
    Heading:=FStyles.Heading(Command,Starred);
    if Heading.IndentAfter or (Heading.Shape='runin') or (Copy(Source,P-1,1)<>'}') then Exit;
    if FHeadingBodyCount=Length(FHeadingBodies) then SetLength(FHeadingBodies,Max(16,FHeadingBodyCount*2));
    After:=P; SkipTeXSpace(Source,After);
    FHeadingBodies[FHeadingBodyCount].First:=P-1;
    FHeadingBodies[FHeadingBodyCount].Last:=After-1; Inc(FHeadingBodyCount);
  end;
  procedure ChangeTopSkip(Points:Double);
  var Index:Integer;
  begin
    if TopSkip=Points then Exit;
    TopSkip:=Points; Index:=FTopSkipEventCount;
    if Index=Length(FTopSkipEvents) then SetLength(FTopSkipEvents,Max(8,Index*2));
    FTopSkipEvents[Index].Offset:=P-1; FTopSkipEvents[Index].Points:=Points;
    Inc(FTopSkipEventCount);
  end;
  procedure OpenAlignmentScope(const Closing:string; const Environment:string='');
  begin
    if AlignmentDepth=Length(AlignmentScopes) then SetLength(AlignmentScopes,Max(16,AlignmentDepth*2));
    AlignmentScopes[AlignmentDepth].Closing:=Closing;
    AlignmentScopes[AlignmentDepth].Environment:=Environment;
    AlignmentScopes[AlignmentDepth].Alignment:=Alignment;
    if TrackSkipStyle then AlignmentScopes[AlignmentDepth].TextStyle:=SkipStyle;
    if TrackTopSkip then AlignmentScopes[AlignmentDepth].TopSkip:=TopSkip;
    if TrackReferenceScopes then AlignmentScopes[AlignmentDepth].Reference:=Current;
    Inc(AlignmentDepth);
  end;
  procedure CloseAlignmentScope(const Closing:string; const Environment:string='');
  begin
    if (AlignmentDepth=0) or (AlignmentScopes[AlignmentDepth-1].Closing<>Closing) or
       (AlignmentScopes[AlignmentDepth-1].Environment<>Environment) then Exit;
    Dec(AlignmentDepth);
    ChangeAlignment(AlignmentScopes[AlignmentDepth].Alignment);
    if TrackSkipStyle then SkipStyle:=AlignmentScopes[AlignmentDepth].TextStyle;
    if TrackTopSkip then ChangeTopSkip(AlignmentScopes[AlignmentDepth].TopSkip);
    if TrackReferenceScopes then begin
      Current:=AlignmentScopes[AlignmentDepth].Reference;
      AlignmentScopes[AlignmentDepth].Reference:=Default(TCurrentReference);
    end;
    AlignmentScopes[AlignmentDepth].Environment:='';
  end;
  procedure DollarScope;
  var Delimiter:string; After:Integer;
  begin
    After:=P+1;
    if Copy(Source,After,1)='$' then Inc(After);
    Delimiter:=Copy(Source,P,After-P);
    if (AlignmentDepth>0) and (AlignmentScopes[AlignmentDepth-1].Closing=Delimiter) then begin
      P:=After; CloseAlignmentScope(Delimiter); Dec(P,Length(Delimiter));
    end else OpenAlignmentScope(Delimiter);
  end;
  procedure SkipArguments;
  begin
    if Copy(Source,P,1)='*' then Inc(P);
    repeat
      Q:=P; SkipTeXSpace(Source,Q);
      if Copy(Source,Q,1)='{' then begin P:=Q; ReadTeXGroup(Source,P,'{','}'); end
      else if Copy(Source,Q,1)='[' then begin P:=Q; ReadTeXGroup(Source,P,'[',']'); end
      else Break;
    until P>Length(Source);
  end;
  function EquationFrame:Integer;
  begin
    Result:=Top;
    while (Result>=0) and (Frames[Result].Kind in [ekNone,ekInline]) do Dec(Result);
  end;
  procedure LoadParskip(const Options:string);
  var Config:TParskipOptions; Glue:TTeXGlue; Assignment:TParagraphSkipAssignment;
      Indent:TLayoutLengthAssignment;
    function ReadGlue(const Text:string; out Glue:TTeXGlue):Boolean;
    var At:Integer; Space:THorizontalSpace;
    begin
      At:=1;
      if not ReadVerticalSkip(Text,'vskip',At,Space,Engine,RegistryLengths(FCounterRegistry)) then Exit(False);
      SkipTeXSpace(Text,At); if At<=Length(Text) then Exit(False);
      Glue:=ParagraphGlue(Space,SkipStyle,Directory); Result:=True;
    end;
  begin
    if ParskipLoaded then Exit;
    ParskipLoaded:=True; Config:=Default(TParskipOptions);
    ReadParskipOptions(ClassPackageOptions,Config); ReadParskipOptions(PassedParskipOptions,Config);
    ReadParskipOptions(Options,Config);
    { parskip.sty sets natural parskip to half the current baseline skip
      by default and adds one fil to its configured parfillskip. }
    SkipStyle.Lengths.Width[llParSkip]:=TextBaselineSkip(SkipStyle)/2;
    if ReadGlue(Config.Skip,Glue) then SkipStyle.Lengths.Width[llParSkip]:=Glue.Width;
    if Config.Indent<>'\parindent' then begin
      Indent:=Default(TLayoutLengthAssignment); Indent.Target:=llParIndent;
      if not ReadLiteralDimension(Config.Indent,Indent.Space.Width) then Indent.Space.Width:=Default(TSpaceDimension);
      ApplyParagraphLength(SkipStyle,Indent,Directory);
    end else SkipStyle.Lengths.IndentAssigned:=True;
    NextAlignment:=Alignment; NextAlignment.Lengths:=SkipStyle.Lengths;
    NextAlignment.Skips[psFinal]:=JustifiedParagraphSkips[psFinal];
    if ReadGlue(Config.Fill,Glue) then begin
      Assignment:=Default(TParagraphSkipAssignment); Assignment.Target:=psFinal; Assignment.Add:=True;
      ApplyParagraphSkip(NextAlignment,Assignment,Glue);
    end;
    ChangeAlignment(NextAlignment);
  end;
  procedure ResetCTeXIndent;
  var Indent:TLayoutLengthAssignment;
  begin
    { CTeX updates automatic indentation during font selection and preserves zero. }
    if (CTeXIndent='') or (SkipStyle.Lengths.Width[llParIndent]=0) then Exit;
    Indent:=Default(TLayoutLengthAssignment); Indent.Target:=llParIndent;
    if not ReadLiteralDimension(CTeXIndent,Indent.Space.Width) and
       not ReadLiteralDimension(CTeXIndent+'\ccwd',Indent.Space.Width) then Exit;
    ApplyParagraphLength(SkipStyle,Indent,Directory);
  end;
  procedure LoadCTeXIndent(const Options:string);
  var P:Integer; Key,Value:string;
  begin
    if CTeXLoaded then Exit;
    CTeXLoaded:=True;
    if CTeXChineseScheme(Options) then CTeXIndent:='2\ccwd';
    P:=1;
    while P<=Length(Options) do begin
      SplitTeXOption(NextTeXListItem(Options,P),Key,Value);
      if Key<>'autoindent' then Continue;
      case Value of
        '', 'true':CTeXIndent:='2\ccwd';
        'false':CTeXIndent:='';
        else CTeXIndent:=Value;
      end;
    end;
    ResetCTeXIndent; RecordParagraphLengths;
  end;
  procedure ReferenceOptions(const Value,Packages:string);
  var First:Integer; Option:string;
  begin
    if (Packages<>'') and not TeXListContains(Packages,'cleveref') then Exit;
    First:=1;
    while First<=Length(Value) do begin
      Option:=NextTeXListItem(Value,First);
      case Option of
        'capitalise','capitalize':FCleverCapitalise:=True;
        'noabbrev':FCleverNoAbbrev:=True;
        'sort','compress','sort&compress','nosort':begin
          FCleverSort:=(Option='sort') or (Option='sort&compress');
          FCleverCompress:=(Option='compress') or (Option='sort&compress');
        end;
      end;
    end;
  end;
  procedure ArgumentLabels(const Text:string; const Ref:TCurrentReference);
  var K,A,Offset:Integer; Key,Cmd,Kind:string;
  begin
    K:=1; Offset:=P-Length(Text)-2;
    while NextTeXCommand(Text,K,Cmd,@A,ShortVerbs) do begin
      if Cmd<>'label' then Continue;
      Key:=ReadLabelKey(Text,K,nil,@Kind);
      if Kind='' then Kind:=Ref.Kind;
      DefineLabel(Key,Ref.Number,Ref.Title,Kind,Ref.Caption,Offset+A-1);
    end;
  end;
  procedure ReadFootnote;
  var Ref:TCurrentReference; Text:string; K,Number,Saved:Integer; Mark:TContextMark;
  begin
    { The kernel uses the local counter for note text in a minipage.
      A separate footnotemark always advances the document counter. }
    Ref.Kind:='footnote'; Ref.Title:=FStyles.Name('footnoteautorefname','footnote');
    if Cmd<>'footnotemark' then
      for K:=Top downto 0 do if Frames[K].Env='minipage' then begin
        Ref.Kind:='mpfootnote'; Ref.Title:=Current.Title; Ref.Caption:=Current.Caption; Break;
      end;
    SkipTeXSpace(Source,P);
    if (P<=Length(Source)) and (Source[P]='[') then begin
      Ref.Number:=ReadTeXGroup(Source,P,'[',']');
      if ResolveIntegerOperand(Ref.Number,FCounterRegistry,Number) then begin
        Saved:=FCounterRegistry.CounterValue(Ref.Kind);
        UpdateCounter(Ref.Kind,ioSet,IntToStr(Number));
        Ref.Number:=CounterNumber(Ref.Kind,'',False);
        UpdateCounter(Ref.Kind,ioSet,IntToStr(Saved));
      end;
    end else if Cmd='footnotetext' then Ref.Number:=CounterNumber(Ref.Kind,'',False)
    else begin Ref.Number:=Advance(Ref.Kind,''); RecordCounters; end;
    Mark:=TContextMark.Create; Mark.Offset:=A; Mark.Counter:=Ref.Kind; Mark.Number:=Ref.Number;
    FMarks.Add(Mark);
    if Cmd<>'footnotemark' then begin
      Text:=ReadTeXGroup(Source,P,'{','}'); ArgumentLabels(Text,Ref);
    end;
  end;
  function NextEquation:string;
  begin
    if SubPrefix='' then Exit(Advance('equation',EquationWithin,DefaultEquationChapter));
    UpdateCounter('equation',ioStep);
    Result:=SubPrefix+FormatTeXCounter(FCounterRegistry.CounterValue('equation'),'alph');
  end;
  procedure StartEnumeration;
  var List:TListMark; Settings,Counter:string;
  begin
    Settings:=ReadTeXGroup(Source,P,'[',']');
    List:=TListMark.Create; FMarks.Add(List);
    List.Offset:=A; List.Counter:='enumerate'; List.Note:=ListSettings;
    List.Options:=Lists.Open(ListSettings,Settings,FCounterRegistry);
    Counter:=Lists.Counter; if Counter='' then Exit;
    UpdateCounter(Counter,ioDeclare);
    UpdateCounter(Counter,ioSet,IntToStr(List.Options.Start-1));
  end;
  procedure NextItem;
  var Counter:string; Marker:TContextMark;
  begin
    Counter:=Lists.Counter; if Counter='' then Exit;
    if Presentation then ReadBeamerOverlay(Source,P);
    SkipTeXSpace(Source,P);
    if Copy(Source,P,1)='[' then begin ReadTeXGroup(Source,P,'[',']'); Exit; end;
    UpdateCounter(Counter,ioStep);
    Marker:=TContextMark.Create; FMarks.Add(Marker); Marker.Offset:=A; Marker.Counter:='item';
    Current.Number:=Lists.Step(FCounterRegistry.CounterValue(Counter),Marker.Number);
    Current.Kind:=Counter; Current.Title:=FStyles.Name('itemautorefname','item');
  end;
  procedure OpenFrame(const EnvName:string; Layout:TEquationKind);
  begin
    Inc(Top);
    if Top=Length(Frames) then SetLength(Frames,Max(8,Top*2));
    with Frames[Top] do begin
      Env:=EnvName; Start:=A; Kind:=Layout; RowStart:=P; OuterReference:=Current;
      if Env='minipage' then begin
        ParentNumber:=FCounterRegistry.CounterValue('mpfootnote');
        UpdateCounter('mpfootnote',ioSet,'0'); RecordCounters;
      end else if Env='subequations' then begin
        ParentPrefix:=SubPrefix; SubPrefix:=NextEquation;
        ParentNumber:=FCounterRegistry.CounterValue('equation');
        UpdateCounter('equation',ioSet,'0'); RecordCounters;
        Current.Number:=SubPrefix; Current.Title:=FStyles.Name('equationautorefname','Equation');
        Current.Kind:='equation'; Current.Caption:='';
      end;
    end;
  end;
  procedure FinishEquation;
  var Item:TContextLabel;
  begin
    with Frames[Top] do begin
      M:=TContextMark.Create; M.Offset:=Start; M.Row:=Row;
      M.Title:=FStyles.Name('equationautorefname','Equation'); M.BareTag:=BareTag;
      if HasTag then M.Number:=Tag
      else if NumberedEquation(Kind,Env) and not Suppressed then M.Number:=NextEquation;
      RecordCounters;
      FMarks.Add(M); Current.Number:=M.Number; Current.Title:=M.Title;
      Current.Kind:='equation'; Current.Caption:='';
      for Item in Pending do begin
        Item.Number:=M.Number; Item.Title:=M.Title;
      end;
      Inc(Row); RowStart:=P; Tag:=''; Pending:=nil; Suppressed:=False; HasTag:=False; BareTag:=False;
    end;
  end;
  procedure CloseFrame(const EnvName:string);
  begin
    if (Top<0) or (Frames[Top].Env<>EnvName) then Exit;
    if EnvName='minipage' then begin
      UpdateCounter('mpfootnote',ioSet,IntToStr(Frames[Top].ParentNumber)); RecordCounters;
    end else if EnvName='subequations' then begin
      SubPrefix:=Frames[Top].ParentPrefix;
      UpdateCounter('equation',ioSet,IntToStr(Frames[Top].ParentNumber)); RecordCounters;
    end else if not (Frames[Top].Kind in [ekNone,ekInline]) then FinishEquation;
    if EnvName='enumerate' then Lists.Close(FCounterRegistry.CounterValue(Lists.Counter));
    Current:=Frames[Top].OuterReference;
    Frames[Top]:=Default(TFrame); Dec(Top);
  end;
  procedure ResetDependents(const Counter:string; Depth:Integer=0);
  var I:Integer; Info:TTheoremInfo;
    procedure Reset(const Name:string);
    begin UpdateCounter(Name,ioSet,'0'); ResetDependents(Name,Depth+1); end;
  begin
    if Depth>16 then Exit;
    for I:=0 to FTheorems.Count-1 do begin
      Info:=TTheoremInfo(FTheorems.Objects[I]);
      if (Info.Within=Counter) and (Info.Counter<>Counter) then Reset(Info.Counter);
    end;
    if (EquationWithin=Counter) and (Counter<>'equation') then Reset('equation');
    if Counter='chapter' then begin Reset('footnote'); Reset('figure'); Reset('table'); end;
  end;
  procedure PageNumbering(const Style:string; Value:Integer; Relative:Boolean=False);
  var N:Integer;
  begin
    N:=Length(FPageNumbers); SetLength(FPageNumbers,N+1); FPageNumbers[N].Offset:=FScanOffset;
    FPageNumbers[N].Value:=Value; FPageNumbers[N].Style:=Style; FPageNumbers[N].Relative:=Relative;
  end;
  procedure ReadHeader;
  begin
    Header:=TeXHeader(Source); HeaderLength:=Header.Size;
    { Standalone layout also receives a bare preamble from the document editor. }
    if HeaderLength=0 then begin
      if HeaderLimit>=0 then HeaderLength:=HeaderLimit
      else if Header.ClassAt>0 then HeaderLength:=Length(Source);
    end;
    Preamble:=Copy(Source,1,HeaderLength);
    ShortVerbs:=ShortVerbDelimiters(Preamble);
  end;
begin
  if (FProjectStart=ProjectStart) and Matches(Source,Directory,Engine,HeaderLimit) then Exit;
  Reused:=(Document<>nil) and (FProjectStart=ProjectStart) and (FHeaderLimit=HeaderLimit) and
    (Directory=FLoadedDirectory) and (Engine=FLoadedEngine) and ApplyWordEdit(Document,Source);
  FHeaderLimit:=HeaderLimit; FProjectStart:=ProjectStart;
  FreeAndNil(NativePageJob);
  if (Document<>nil) and (ProjectStart<0) and DeferNativePages then begin
    { Retain immutable paragraph strings, independent of later editor changes. }
    if FParsedSource=nil then FParsedSource:=TTeXDocument.Create;
    FParsedSource.Assign(Document);
  end else FreeAndNil(FParsedSource);
  FLoadedSource:=Source; FLoadedDirectory:=Directory; FLoadedEngine:=Engine;
  { Page view supplies the new map after layout. Keep shifted offsets long
    enough to distinguish a moved page break from an ordinary word edit. }
  if not (Reused and NativePageLayout and (FPageCount>0)) then begin
    FSourcePages:=nil; FPageCount:=0; NativePageWidth:=0; Inc(FPageRevision);
  end;
  if Reused then Exit;
  FPreviewHeader:=''; FPreviewPrefix:=''; FPreviewStyles:=''; FPageNumbers:=nil; FCounterEventCount:=0;
  FAlignmentEventCount:=0; FTopSkipEventCount:=0; FHeadingBodyCount:=0;
  ReadHeader;
  Source:=ActiveTeXSource(Source,Engine,ShortVerbs,HeaderLength);
  if Pointer(Source)<>Pointer(FLoadedSource) then ReadHeader;
  { Keep the master's actual byte positions for labels, but give each child
    paragraph only declarations in scope where the file was included. }
  FInheritedDeclarations:='';
  if ProjectStart>HeaderLength then FInheritedDeclarations:=TeXContextDeclarations(
    MaskShortVerbs(Copy(Source,HeaderLength+1,ProjectStart-HeaderLength),ShortVerbs),True,True);
  if Source='' then FreeAndNil(NativePageMeasurements);
  for I:=0 to FTheorems.Count-1 do FTheorems.Objects[I].Free;
  FAliases.Clear; FTheorems.Clear; FLabels.Clear; FMarks.Clear; ContentsCount:=0;
  FReferenceNames.Clear;
  FCleverCapitalise:=False; FCleverNoAbbrev:=False; FCleverSort:=True; FCleverCompress:=True;
  Presentation:=BeamerSettings(Preamble).Enabled; FrameAfter:=0;
  FInitialAlignment:=DefaultParagraphAlignment(Presentation); AlignmentDepth:=0;
  TrackSkips:=HasParagraphSkips(Source);
  TrackTopSkip:=Pos('\topskip',Source)>0;
  TrackParskip:=Pos('parskip',Preamble)>0; ParskipLoaded:=False;
  TrackCTeX:=Pos('ctex',Preamble)>0; CTeXLoaded:=False;
  PassedParskipOptions:=''; PassedCTeXOptions:=''; CTeXIndent:='';
  TrackLengths:=HasParagraphLengths(Source) or TrackParskip or TrackCTeX;
  TrackSkipStyle:=TrackSkips or TrackTopSkip or TrackLengths;
  FInitialTopSkip:=DocumentFontPoints(Preamble); TopSkip:=FInitialTopSkip;
  TrackPenalties:=(Pos('penalty',Source)>0) or (Pos('\samepage',Source)>0) or (Pos('\allowdisplaybreaks',Source)>0) or
    (Pos('tolerance',Source)>0) or (Pos('demerits',Source)>0) or (Pos('hyphenmin',Source)>0) or
    (Pos('\uchyph',Source)>0) or (Pos('\sloppy',Source)>0) or (Pos('\fussy',Source)>0);
  TrackReferenceScopes:=Pos('\refstepcounter',Source)>0;
  TrackAlignment:=TrackSkipStyle or TrackPenalties or TrackReferenceScopes or (Pos('\centering',Source)>0) or
    (Pos('\raggedleft',Source)>0) or (Pos('\raggedright',Source)>0);
  SkipStyle.Points:=FInitialTopSkip;
  if TrackSkipStyle then begin
    SkipStyle:=InitialTextStyle(Preamble,Directory,Engine,nil,False);
    SkipStyle.Lengths.Width[llParIndent]:=DocumentClassParagraphIndent(Preamble,SkipStyle.Points,Engine);
    FInitialAlignment.Lengths:=SkipStyle.Lengths;
  end else FInitialAlignment.Lengths.Width[llParIndent]:=DocumentClassParagraphIndent(Preamble,0,Engine);
  if (Preamble<>FStyleSource) or (Directory<>FStyleDirectory) or (Engine<>FStyleEngine) or (FStyleSource='') then begin
    FStyleDeclarations:=''; FreeAndNil(FParagraphStyles);
    FTextRevision:=0; FTextHeader:='';
    if FBaseRegistry=nil then FBaseRegistry:=TMacroRegistry.Create;
    FBaseRegistry.Load(Preamble,Directory,Engine);
    FBaseStyles.Load(Preamble,Directory,FBaseRegistry);
    FStyleSource:=Preamble; FStyleDirectory:=Directory; FStyleEngine:=Engine;
  end;
  FStyles.Assign(FBaseStyles); FCounterRegistry:=FStyles.CounterRegistry;
  if not FBaseRegistry.AMSMath then FInitialAlignment.Penalties[ppDisplay]:=100;
  Alignment:=FInitialAlignment; FInitialAlignmentKey:=ParagraphAlignmentKey(FInitialAlignment);
  if Presentation then for Name in TStringArray.Create('theorem','corollary','fact','lemma','problem','solution',
    'definition','definitions','example','examples') do begin
    T:=TTheoremInfo.Create; T.Name:=Name; T.Title:=UpCase(Name[1])+Copy(Name,2,MaxInt);
    T.Style:=BeamerTheoremStyle(Name); T.Counter:='theorem';
    if Pos('envcountsect',Preamble)>0 then T.Within:='section';
    FTheorems.AddObject(Name,T);
  end;
  FInitialSections:=FCounterRegistry.Sections;
  if not FInitialSections.Enabled then FInitialSections:=InitialSectionState(FStyles.HasChapters,FStyles.NumberDepth);
  FSections:=FInitialSections; FCounterRegistry.Sections:=FSections;
  FInitialCounters:=FCounterRegistry.DocumentCounterValues;
  P:=1; Style:='plain'; Current:=Default(TCurrentReference); Frames:=nil; EquationWithin:='';
  Lists:=Default(TListCounters); ListSettings:='';
  Top:=-1; SubPrefix:=''; DefaultEquationChapter:=FStyles.HasChapters;
  if DefaultEquationChapter then EquationWithin:='chapter';
  while P<=Length(Source) do
  begin
    FScanOffset:=P-1;
    if (P>HeaderLength) and (Source[P] in ShortVerbs) and SkipShortVerb(Source,P) then Continue;
    if Source[P]='%' then begin P:=TeXLineEnd(Source,P); Continue; end;
    if TrackAlignment then case Source[P] of
      '{':OpenAlignmentScope('}');
      '}':begin Inc(P); CloseAlignmentScope('}'); Continue; end;
      '$':DollarScope;
    end;
    if (Source[P]='$') and (P<Length(Source)) and (Source[P+1]='$') then begin
      A:=P-1; Inc(P,2);
      if (Top>=0) and (Frames[Top].Env='$$') then CloseFrame('$$') else OpenFrame('$$',ekDisplay);
      Continue;
    end;
    if Source[P]<>'\' then begin Inc(P); Continue; end;
    if (P>HeaderLength) and SelectTeXBranch(Source,P,FCounterRegistry,cmUnspecified,@Unclosed) then Continue;
    Q:=P; if ReadTeXDefinition(Source,Q) or ReadTeXSwitch(Source,Q,FCounterRegistry) then begin
      if P>Length(Preamble) then FStyles.Apply(Copy(Source,P,Q-P),False,@FSections); P:=Q; Continue;
    end;
    if SkipTeXLiteral(Source,Q) then begin P:=Q; Continue; end;
    A:=P-1; Cmd:=ReadTeXCommand(Source,P);
    if SkipURLTarget(Source,Cmd,P) then Continue;
    if TrackAlignment then begin
      if ReadParagraphAlignment(Cmd,Mode) and FStyles.StandardDefinition(Cmd) then begin
        NextAlignment:=Alignment;
        SetParagraphAlignment(NextAlignment,Mode); ChangeAlignment(NextAlignment); Continue;
      end;
      Q:=P;
      if TrackPenalties and ReadPenaltySetting(Source,Cmd,Q,PenaltyKind,PagePenalty) and
         FStyles.StandardDefinition(Cmd) then begin
        P:=Q; NextAlignment:=Alignment;
        SetParagraphPenalty(NextAlignment,PenaltyKind,PagePenalty,Cmd,SkipStyle.Points);
        SkipStyle.Lengths:=NextAlignment.Lengths;
        ChangeAlignment(NextAlignment); Continue;
      end;
      if TrackSkipStyle and SpacingAssignment(Cmd) and FStyles.StandardDefinition(Cmd) then begin
        LayoutLengths:=FCounterRegistry.Lengths; SetTextLengths(LayoutLengths,SkipStyle);
        LayoutLengths.Put(lmTopSkip,TopSkip);
        Q:=P;
        if (TrackTopSkip or TrackLengths) and
          ReadLayoutLengthAssignment(Source,Cmd,Q,LengthAssignment,[llTopSkip]+ParagraphLengthRegisters,Engine,@LayoutLengths) then begin
          P:=Q;
          if LengthAssignment.Target=llTopSkip then begin
            TopSkipGlue:=ParagraphGlue(LengthAssignment.Space,SkipStyle,Directory); NextTopSkip:=TopSkipGlue.Width;
            if LengthAssignment.Add then NextTopSkip:=NextTopSkip+TopSkip;
            NextTopSkip:=EnsureRange(NextTopSkip,-16384,16384);
            if LengthAssignment.Global then for I:=0 to AlignmentDepth-1 do AlignmentScopes[I].TopSkip:=NextTopSkip;
            ChangeTopSkip(NextTopSkip);
          end else begin
            ApplyParagraphLength(SkipStyle,LengthAssignment,Directory);
            if LengthAssignment.Global then for I:=0 to AlignmentDepth-1 do with AlignmentScopes[I] do begin
              CopyParagraphLength(TextStyle.Lengths,SkipStyle.Lengths,LengthAssignment.Target);
              Alignment.Lengths:=TextStyle.Lengths;
            end;
            RecordParagraphLengths;
          end;
          Continue;
        end;
        if TrackSkips then begin
          Q:=P;
          if ReadParagraphSkipAssignment(Source,Cmd,Q,SkipAssignment,Engine,@LayoutLengths) then begin
            P:=Q; NextAlignment:=Alignment;
            ApplyParagraphSkip(NextAlignment,SkipAssignment,ParagraphGlue(SkipAssignment.Space,SkipStyle,Directory));
            ChangeAlignment(NextAlignment); Continue;
          end;
        end;
      end;
      if TrackSkipStyle and IsTextStyleSwitch(Cmd) and
        FStyles.StandardDefinition(Cmd) then begin
        ReadTextStyleArguments(Source,Cmd,P); ApplyTextStyle(SkipStyle,Copy(Source,A+1,P-A-1),Directory);
        if TrackLengths then RecordParagraphLengths;
        Continue;
      end;
      if TrackLengths and (Cmd='begin') then begin
        Q:=P;
        if ReadTeXGroup(Source,Q,'{','}')='document' then begin
          P:=Q; ApplyTextStyle(SkipStyle,'\normalsize',Directory);
          ResetCTeXIndent; RecordParagraphLengths; Continue;
        end;
      end;
      case Cmd of
        'begingroup':OpenAlignmentScope('endgroup');
        'bgroup':OpenAlignmentScope('}');
        'endgroup':CloseAlignmentScope('endgroup');
        'egroup':CloseAlignmentScope('}');
        '(':OpenAlignmentScope(')');
        '[':OpenAlignmentScope(']');
        ')',']':CloseAlignmentScope(Cmd);
      end;
    end;
    if Presentation and (A>=HeaderLength) then begin
      if ((Cmd='begin') or (Cmd='frame')) and ReadBeamerFrame(Source,A+1,SlideFrame) then begin
        FrameAfter:=SlideFrame.After;
        if (SlideFrame.Selection<>'0') and (Pos('noframenumbering',SlideFrame.Options)=0) then Advance('framenumber','');
        RecordCounters;
      end else if (Cmd='maketitle') and (P>=FrameAfter) then begin Advance('framenumber',''); RecordCounters; end;
    end;
    if (Cmd='crefname') or (Cmd='Crefname') then begin
      Name:=ReadTeXGroup(Source,P,'{','}'); Value:=ReadTeXGroup(Source,P,'{','}'); Title:=ReadTeXGroup(Source,P,'{','}');
      Within:=''; if Cmd='Crefname' then Within:='capital-';
      FReferenceNames.Values[Name+':'+Within+'one']:=Value; FReferenceNames.Values[Name+':'+Within+'many']:=Title; Continue;
    end;
    if (Cmd='titleformat') or (Cmd='titlespacing') or (Cmd='ctexset') then begin
      SkipArguments;
      if A>=HeaderLength then FStyles.Apply(Copy(Source,A+1,P-A-1));
      Continue;
    end;
    if Cmd='pagenumbering' then begin PageNumbering(ReadTeXGroup(Source,P,'{','}'),1); Continue; end;
    if (HeaderLength=0) or (A<HeaderLength) then begin
      if (Cmd='documentclass') or IsPackageCommand(Cmd) then begin
        ReadPackageDeclaration(Source,P,Value,Name);
        if Cmd='documentclass' then begin
          if (Name='ctexart') or (Name='ctexbook') or (Name='ctexrep') or (Name='ctexbeamer') then
            LoadCTeXIndent(PassedCTeXOptions+','+Value);
          ClassPackageOptions:=Value; Name:='';
        end else if TrackParskip or TrackCTeX then begin
          I:=1;
          while I<=Length(Name) do case NextTeXListItem(Name,I) of
            'ctex':LoadCTeXIndent(ClassPackageOptions+','+PassedCTeXOptions+','+Value);
            'parskip':LoadParskip(Value);
          end;
        end;
        ReferenceOptions(Value,Name); Continue;
      end;
      if Cmd='PassOptionsToPackage' then begin
        Value:=ReadTeXGroup(Source,P,'{','}'); Name:=ReadTeXGroup(Source,P,'{','}');
        if TrackParskip and not ParskipLoaded and TeXListContains(Name,'parskip') then
          PassedParskipOptions:=PassedParskipOptions+','+Value;
        if TrackCTeX and not CTeXLoaded and TeXListContains(Name,'ctex') then
          PassedCTeXOptions:=PassedCTeXOptions+','+Value;
        ReferenceOptions(Value,Name); Continue;
      end;
    end;
    if Cmd='setlist' then begin
      if Copy(Source,P,1)='*' then Inc(P);
      ReadTeXGroup(Source,P,'[',']'); ReadTeXGroup(Source,P,'{','}');
      ListSettings:=ListSettings+Copy(Source,A+1,P-A-1)+LineEnding;
      Continue;
    end;
    { Configuration arguments are data, not body headings or equations. }
    if (HeaderLength>0) and (A<HeaderLength) and
      not ((Cmd='theoremstyle') or (Cmd='newtheoremstyle') or (Cmd='newtheorem') or
        (Cmd='newaliascnt') or (Cmd='aliascntresetthe') or (Cmd='numberwithin') or
        (Cmd='counterwithin') or (Cmd='setcounter') or (Cmd='addtocounter') or
        (Cmd='stepcounter') or (Cmd='refstepcounter') or (Cmd='newcounter')) then begin
      SkipArguments; Continue;
    end;
    { Citation text comes from source bibitems, or the citation key. Do not
      import stale bibliography output into the independent editor layout. }
    if Cmd='bibliography' then begin ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if Cmd='[' then begin OpenFrame('\[',ekDisplay); Continue; end;
    if Cmd=']' then begin CloseFrame('\['); Continue; end;
    if Cmd='theoremstyle' then begin Style:=ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if Cmd='newtheoremstyle' then
    begin for I:=1 to 9 do ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if Cmd='newaliascnt' then begin
      Name:=ReadTeXGroup(Source,P,'{','}'); Value:=ReadTeXGroup(Source,P,'{','}');
      for I:=0 to FAliases.Count do begin
        if FAliases.Values[Value]='' then Break; Value:=FAliases.Values[Value];
      end;
      if (Name<>'') and (Name<>Value) then FAliases.Values[Name]:=Value;
      Continue;
    end;
    if Cmd='aliascntresetthe' then begin ReadTeXGroup(Source,P,'{','}'); Continue; end;
    if Cmd='newtheorem' then begin
      if not ReadTheoremArguments(Source,P,TheoremArgs) then Continue;
      Name:=TheoremArgs.Name; Shared:=TheoremArgs.Shared;
      if FAliases.Values[Shared]<>'' then Shared:=FAliases.Values[Shared];
      T:=TTheoremInfo.Create; T.Name:=Name; T.Title:=TheoremArgs.Title; T.Style:=Style; T.Starred:=TheoremArgs.Starred; T.Within:=TheoremArgs.Within;
      if Shared='' then T.Counter:=Name else begin T.Counter:=Shared; if Theorem(Shared)<>nil then begin T.Within:=Theorem(Shared).Within; T.Counter:=Theorem(Shared).Counter; end; end;
      I:=FTheorems.IndexOf(Name); if I>=0 then begin FTheorems.Objects[I].Free; FTheorems.Objects[I]:=T; end else FTheorems.AddObject(Name,T);
      if not TheoremArgs.Starred and (Shared='') and not FCounterRegistry.IsDefined('c@'+Name) then UpdateCounter(Name,ioDeclare);
      Continue;
    end;
    if (Cmd='numberwithin') or (Cmd='counterwithin') then
    begin Name:=ReadTeXGroup(Source,P,'{','}'); Within:=ReadTeXGroup(Source,P,'{','}'); if Name='equation' then begin EquationWithin:=Within; DefaultEquationChapter:=False; end; Continue; end;
    if (Cmd='appendix') or (Cmd='frontmatter') or (Cmd='mainmatter') or (Cmd='backmatter') then begin
      ApplySectionCommand(FSections,'\'+Cmd); FStyles.Apply('\'+Cmd);
      FCounterRegistry.Sections:=FSections;
      if Cmd='frontmatter' then PageNumbering('roman',1)
      else if Cmd='mainmatter' then PageNumbering('arabic',1);
      RecordCounters; Continue;
    end;
    if (Cmd='newcounter') or (Cmd='setcounter') or (Cmd='addtocounter') or
       (Cmd='stepcounter') or (Cmd='refstepcounter') then
    begin
      Q:=A+1; if not ReadTeXRegisterAssignment(Source,Q,CounterAssignment,FCounterRegistry) then Continue;
      P:=Q; Name:=Copy(CounterAssignment.Name,3,MaxInt);
      if Name='page' then begin
        if CounterAssignment.Operation=ioStep then PageNumbering('',1,True)
        else if (CounterAssignment.Operation in [ioSet,ioAdd]) and
          ResolveIntegerOperand(CounterAssignment.Operand,FCounterRegistry,N) then
          PageNumbering('',N,CounterAssignment.Operation=ioAdd);
      end;
      if A<HeaderLength then Continue;
      FCounterRegistry.ApplyRegister(CounterAssignment); FSections:=FCounterRegistry.Sections;
      if (CounterAssignment.Operation=ioStep) and FCounterRegistry.IsDefined(CounterAssignment.Name) then begin
        ResetDependents(Name);
        Level:=SectionIndex(Name);
        if Level>0 then for I:=Level+1 to High(SectionNames) do ResetDependents(SectionNames[I]);
        if Cmd='refstepcounter' then begin
          Within:=''; DefaultChapter:=False;
          T:=Theorem(Name); if T<>nil then Within:=T.Within
          else if Name='equation' then begin Within:=EquationWithin; DefaultChapter:=DefaultEquationChapter; end
          else if FStyles.HasChapters and ((Name='figure') or (Name='table')) then begin Within:='chapter'; DefaultChapter:=True; end;
          Current.Number:=CounterNumber(Name,Within,DefaultChapter);
          Current.Kind:=Name; Title:=Name; if Title<>'' then Title[1]:=UpCase(Title[1]);
          Current.Title:=FStyles.Name(Name+'autorefname',Title); Current.Caption:='';
        end;
      end;
      RecordCounters; Continue;
    end;
    if (Cmd='footnote') or (Cmd='footnotemark') or (Cmd='footnotetext') then begin
      if FStyles.StandardDefinition(Cmd) then ReadFootnote;
      Continue;
    end;
    if (Cmd='addcontentsline') and (A>=HeaderLength) then begin
      Value:=ReadTeXGroup(Source,P,'{','}'); Name:=ReadTeXGroup(Source,P,'{','}');
      ShortTitle:=ReadTeXGroup(Source,P,'{','}'); AddContents(Value,Name,'',True); Continue;
    end;
    Level:=SectionIndex(Cmd);
    if (Level>=0) and ((Level<>1) or FSections.Chapters) and FStyles.StandardDefinition(Cmd) then
    begin
      ReadCaption; RecordHeadingBody(Cmd,Star);
      if Star then begin ArgumentLabels(Value,Current); Continue; end;
      M:=TContextMark.Create; M.Offset:=A; M.Counter:=Cmd; FMarks.Add(M);
      if FCounterRegistry.AdvanceSection(Cmd,False,nil) then begin
        FSections:=FCounterRegistry.Sections;
        Current.Kind:=Cmd; Current.Caption:=Value; Current.Number:=FStyles.HeadingNumber(FSections,Cmd); Current.Title:=Cmd;
        M.Number:=Current.Number; if Cmd='part' then Current.Title:='Part';
        Current.Title:=FStyles.Name(Cmd+'autorefname',Current.Title);
        if FSections.Appendix and (Level=2-Ord(FStyles.HasChapters)) then begin
          Current.Kind:='appendix'; Current.Title:=FStyles.Name('appendixautorefname','Appendix');
        end;
        ResetDependents(Cmd);
        if Level>0 then for I:=Level+1 to High(SectionNames) do ResetDependents(SectionNames[I]);
        RecordCounters;
      end;
      AddContents('toc',Cmd,M.Number);
      ArgumentLabels(Value,Current); Continue;
    end;
    if Cmd='begin' then
    begin
      Name:=ReadTeXGroup(Source,P,'{','}');
      if Presentation then ReadBeamerOverlay(Source,P);
      if IsTeXVerbatimEnvironment(Name) then
      begin Value:='\end{'+Name+'}'; Q:=Pos(Value,Copy(Source,P,MaxInt)); if Q>0 then Inc(P,Q-1+Length(Value)) else P:=Length(Source)+1; Continue; end;
      if TrackAlignment and (Name<>'document') then OpenAlignmentScope('end',Name);
      if Name='enumerate' then StartEnumeration;
      OpenFrame(Name,EquationKind(Name));
      T:=Theorem(Name);
      if (T<>nil) or (Name='proof') then
      begin
        M:=TContextMark.Create; M.Offset:=A;
        if T<>nil then begin
          M.Title:=T.Title;
          if not T.Starred then begin M.Number:=Advance(T.Counter,T.Within); RecordCounters; end;
        end else M.Title:=FStyles.Name('proofname','Proof');
        SkipTeXSpace(Source,P); if (P<=Length(Source)) and (Source[P]='[') then begin Value:=ReadTeXGroup(Source,P,'[',']'); if Name='proof' then M.Title:=Value else M.Note:=Value; end;
        FMarks.Add(M); Current.Number:=M.Number; if T<>nil then Current.Title:=FStyles.Name(T.Name+'autorefname',T.Title) else Current.Title:=M.Title;
        Current.Kind:=Name; Current.Caption:=M.Note;
      end;
      Continue;
    end;
    if (Cmd='item') and (Top>=0) and (Frames[Top].Env='enumerate') then begin NextItem; Continue; end;
    if (Top>=0) and (Frames[Top].Kind in RowEquations) then begin
      if Cmd='\' then begin
        if (P<=Length(Source)) and (Source[P]='*') then Inc(P);
        ReadTeXGroup(Source,P,'[',']');
        FinishEquation; Continue;
      end;
      if (Cmd='intertext') or (Cmd='shortintertext') then begin
        Q:=Frames[Top].RowStart; SkipTeXSpace(Source,Q);
        if Q<=A then FinishEquation;
        ReadTeXGroup(Source,P,'{','}'); Frames[Top].RowStart:=P; Continue;
      end;
    end;
    if Cmd='end' then
    begin
      Name:=ReadTeXGroup(Source,P,'{','}');
      CloseFrame(Name);
      if TrackAlignment then CloseAlignmentScope('end',Name);
      Continue;
    end;
    if (Cmd='captionof') or ((Cmd='caption') and (Top>=0)) then begin
      Name:=''; ReadCaption;
      if Cmd='caption' then for J:=Top downto 0 do begin
        Name:=StringReplace(Frames[J].Env,'*','',[]);
        if Name='wrapfigure' then Name:='figure' else if (Name='wraptable') or (Name='longtable') then Name:='table';
        if (Name='table') or (Name='figure') then Break;
      end;
      if (Name='table') or (Name='figure') then begin
        M:=TContextMark.Create; M.Offset:=A; M.Counter:=Name;
        if Name='figure' then Title:='Figure' else Title:='Table'; M.Title:=FStyles.Name(Name+'name',Title);
        Within:=''; if FStyles.HasChapters then Within:='chapter';
        if not Star then begin
          M.Number:=Advance(Name,Within,FStyles.HasChapters); RecordCounters;
          if Name='figure' then AddContents('lof',Name,M.Number) else AddContents('lot',Name,M.Number);
          Current.Number:=M.Number; Current.Title:=FStyles.Name(Name+'autorefname',M.Title);
          Current.Kind:=Name; Current.Caption:=ShortTitle; ArgumentLabels(Value,Current);
        end;
        M.Note:=Value; FMarks.Add(M);
      end;
      Continue;
    end;
    if Cmd='tag' then
    begin
      I:=EquationFrame; if I<0 then Continue;
      Frames[I].BareTag:=(P<=Length(Source)) and (Source[P]='*');
      if Frames[I].BareTag then Inc(P);
      Frames[I].Tag:=ReadTeXGroup(Source,P,'{','}'); Frames[I].HasTag:=True; Continue;
    end;
    if (Cmd='notag') or (Cmd='nonumber') then begin I:=EquationFrame; if I>=0 then Frames[I].Suppressed:=True; end;
    if Cmd='label' then
    begin
      Name:=ReadLabelKey(Source,P,nil,@Value); if Name='' then Continue;
      I:=EquationFrame;
      if I<0 then begin
        if Value='' then Value:=Current.Kind;
        DefineLabel(Name,Current.Number,Current.Title,Value,Current.Caption,A);
      end else with Frames[I] do begin
        if Value='' then Value:='equation';
        SetLength(Pending,Length(Pending)+1);
        Pending[High(Pending)]:=DefineLabel(Name,'','',Value,'',A);
      end;
    end;
  end;
  FActiveSource:=Source; InitializeScriptSpace(Source,HeaderLength);
  FBibliographyData.Load(Source,Directory,FCitations);
  { Equation marks are completed at their closing delimiter, so nested
    environments can arrive out of order. Sort the owned list once rather
    than scanning it for every heading, equation row and contents entry. }
  FMarks.Sort(@CompareContextMarks); SetLength(FContents,ContentsCount);
  if Length(FAlignmentEvents)>Max(16,FAlignmentEventCount*4) then SetLength(FAlignmentEvents,FAlignmentEventCount);
  if Length(FHeadingBodies)>Max(16,FHeadingBodyCount*4) then SetLength(FHeadingBodies,FHeadingBodyCount);
  if Length(FCounterEvents)>Max(32,FCounterEventCount*4) then SetLength(FCounterEvents,Max(32,FCounterEventCount*2));
  { The declaration index retains conditional tests and their branches.
    The selected engine and active preamble are also part of the layout key. }
  if Document<>nil then NewKey:=LayoutKey(Document.DeclarationsBefore(Document.Blocks.Count))
  else NewKey:=LayoutKey(TeXContextDeclarations(FActiveSource,False,True));
  if NewKey<>FLayoutKey then begin
    FLayoutKey:=NewKey; Inc(FLayoutRevision); FreeAndNil(NativePageMeasurements);
  end;
end;

{ Stream visible metadata into a fixed-size cache key. Prose edits can move
  source offsets without changing the layout of other paragraphs. }
function TTeXContext.LayoutKey(const Declarations:string):string;
var Hash:TSHA1Context; Digest:TSHA1Digest; I:Integer;
    L:TContextLabel; T:TTheoremInfo; M:TContextMark;
  procedure Number(Value:Integer);
  begin SHA1Update(Hash,Value,SizeOf(Value)); end;
  procedure Fields(const Values:array of string);
  var S:string;
  begin
    for S in Values do begin
      Number(Length(S));
      if S<>'' then SHA1Update(Hash,S[1],Length(S));
    end;
  end;
begin
  SHA1Init(Hash);
  Fields([FStyleSource,FLoadedDirectory,FLoadedEngine,Declarations,
    FCitations.Text,FReferenceNames.Text,FBibliographyData.LayoutSignature]);
  Number(FLuaScriptSpace); Number(FLabels.Count);
  for I:=0 to FLabels.Count-1 do begin
    L:=TContextLabel(FLabels.Objects[I]);
    Fields([FLabels[I],L.Number,L.Title,L.Kind,L.Caption]);
  end;
  Number(Length(FPageNumbers));
  for I:=0 to High(FPageNumbers) do begin
    Fields([FPageNumbers[I].Style]); Number(FPageNumbers[I].Value); Number(Ord(FPageNumbers[I].Relative));
  end;
  Number(FTheorems.Count);
  for I:=0 to FTheorems.Count-1 do begin
    T:=TTheoremInfo(FTheorems.Objects[I]);
    Fields([T.Name,T.Title,T.Style,T.Counter,T.Within]); Number(Ord(T.Starred));
  end;
  Number(FMarks.Count);
  for I:=0 to FMarks.Count-1 do begin
    M:=TContextMark(FMarks[I]);
    Fields([M.Number,M.Title,M.Note,M.Counter]); Number(Ord(M.BareTag));
  end;
  Number(FCounterEventCount);
  for I:=0 to FCounterEventCount-1 do with FCounterEvents[I] do begin
    Number(Ord(Sections.Appendix)); Number(Ord(Sections.MainMatter)); Number(Sections.NumberDepth);
    SHA1Update(Hash,Sections.Values,SizeOf(Sections.Values));
    SHA1Update(Hash,Values,SizeOf(Values));
  end;
  SHA1Final(Hash,Digest); Result:=SHA1Print(Digest);
end;
end.
