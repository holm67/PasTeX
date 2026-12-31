unit GeneratedPreview;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Types, Graphics, PreviewImage, VectorPreview, TeXContext, TeXMacros, NativePagination, TeXStyles, NativeGenerated;
type
  TGeneratedLink=record Bounds:TVectorImageBounds; Offset,Page:Integer; URI:string; end;
  TGeneratedLinks=array of TGeneratedLink;
  TGeneratedPreview=class
  private
    FPNG:RawByteString;
    FPicture:TPicture;
    FNative,FPending:TObject;
    FMeasureOnly:Boolean;
    FMeasureRows:TGeneratedRows;
    procedure LoadTextLayout(const XML:string; Page:Integer);
  public
    Width,Height:Integer;
    Source,RenderedText:string;
    Characters:TVectorImageRegions;
    Surface:TPreviewSurface;
    Links:TGeneratedLinks;
    constructor Create(MeasureOnly:Boolean=False);
    destructor Destroy; override;
    procedure IndexTitle(const Text:string; Box:TObject);
    procedure Load(Image:TPreviewImage; const Text:string; Context:TTeXContext; const LayoutXML:string=''; LayoutPage:Integer=1);
    procedure Draw(Canvas:TCanvas; const Bounds:TRect);
    function EnsureNative(Canvas:TCanvas; const Text,Directory:string; Context:TTeXContext;
      LayoutWidth,FontSize:Integer; Scale,PixelsPerEm:Double; Macros:TMacroRegistry; const Engine:string='';
      PreparedStyles:TTeXStyles=nil; Deadline:QWord=0):Boolean;
    function IsNative:Boolean;
    function PageLines:TPageLines;
    procedure Paginate(FirstRoom,BodyHeight,Gap:Integer; TopSkip:Integer=0);
    procedure PlacePageLines(const Shifts:TPageShifts; NewHeight:Integer);
    procedure ScalePage(Factor:Double);
    function NativeHeight:Integer;
    function Hit(X,Y:Double):Integer;
    function SelectedText(First,Last:Integer):string;
    function SelectionBounds(First,Last:Integer):TVectorImageRegions;
  end;
procedure EnsureNativePages(Canvas:TCanvas; Context:TTeXContext; const Directory,Engine:string);
function AdvanceNativePages(Context:TTeXContext; Deadline:QWord):Boolean;
implementation
uses Math, LazUTF8, TeXDocument, DocumentOutline, TeXBibliography, TeXLayout, DraftLayout, MathModel, ParagraphModel, UITheme, TeXDocumentMetrics, NativeFloats, TeXTextStyle;
type
  TNativeRow=class
    Body,LabelBox,PageBox:TDraftBox;
    LinkSource:string;
    X,Y,Origin,Height,BaseHeight,LabelX,PageX,Target,FirstGroup,LastGroup:Integer;
    LabelShift,PageShift,LastRight,LastBaseline:Integer;
    Leaders:Boolean;
    function AlignBaselines:Integer;
    destructor Destroy; override;
  end;
  TPageMeasureSettings=class
    Directory,Engine:string;
    PixelsPerInch:Integer;
    function Matches(const ADirectory,AEngine:string; Resolution:Integer):Boolean;
  end;
  TPageMeasureKey=record
    Source,Declarations:string;
    Contents:TGeneratedRows;
    Alignment:QWord;
    Version,Counter:Integer;
    SkipChanges,UsesPages:Boolean;
    Kind:TPageKind;
  end;
  TPageMeasureKeys=array of TPageMeasureKey;
  TPageMeasurementCache=class(TPageMeasureSettings)
    Keys:TPageMeasureKeys;
    Blocks:TPageBlocks;
    Count:Integer;
    function Lookup(I,NewCount:Integer; const Key:TPageMeasureKey):Integer;
    procedure Store(var NewKeys:TPageMeasureKeys; var Flow:TPageBlocks);
  end;
var BuildingPages:Boolean;
function TPageMeasureSettings.Matches(const ADirectory,AEngine:string; Resolution:Integer):Boolean;
begin
  Result:=(PixelsPerInch=Resolution) and (Engine=AEngine) and (Directory=ADirectory);
end;
function TPageMeasurementCache.Lookup(I,NewCount:Integer; const Key:TPageMeasureKey):Integer;
  function Same(J:Integer):Boolean;
  begin
    Result:=(J>=0) and (J<Length(Keys)) and (Keys[J].Source<>'') and
      (Keys[J].Alignment=Key.Alignment) and (Keys[J].Version=Key.Version) and
      (Keys[J].Counter=Key.Counter) and (Keys[J].SkipChanges=Key.SkipChanges) and
      (Keys[J].Kind=Key.Kind) and (Keys[J].Source=Key.Source);
  end;
begin
  { An insertion or deletion leaves a prefix and a shifted suffix. }
  if Same(I) then Exit(I);
  if (NewCount<>Count) and Same(I+Count-NewCount) then Exit(I+Count-NewCount);
  Result:=-1;
end;

procedure TPageMeasurementCache.Store(var NewKeys:TPageMeasureKeys; var Flow:TPageBlocks);
const Limit=2*1024*1024; Entry=SizeOf(TPageBlock)+SizeOf(TPageMeasureKey);
var I,N,Bytes,Remaining,Shared:Integer; Row:TGeneratedRow;
begin
  { Take the finished geometry. The strings share the document's immutable
    buffers. Bound their lifetime too, in case the editor replaces the text. }
  Count:=Length(Flow); N:=Min(Count,Limit div (Entry+2*SizeOf(TPageLine)));
  Keys:=NewKeys; NewKeys:=nil; Blocks:=Flow; Flow:=nil;
  if Count>N then begin SetLength(Keys,N); SetLength(Blocks,N); end;
  Remaining:=Limit-N*Entry; Shared:=8*1024*1024;
  for I:=0 to N-1 do begin
    Blocks[I].Shifts:=nil;
    Bytes:=Length(Blocks[I].Lines)*SizeOf(TPageLine)+Length(Blocks[I].Spaces)*SizeOf(TPageLineSpace)+
      Length(Blocks[I].Contributions)*SizeOf(TPageLineContribution)+Length(Keys[I].Declarations);
    for Row in Keys[I].Contents do
      Inc(Bytes,SizeOf(Row)+Length(Row.Text)+Length(Row.LabelText)+Length(Row.Page));
    if (Bytes>Remaining) or (Length(Keys[I].Source)>Shared) then begin
      Blocks[I]:=Default(TPageBlock); Keys[I]:=Default(TPageMeasureKey);
    end else begin Dec(Remaining,Bytes); Dec(Shared,Length(Keys[I].Source)); end;
  end;
end;
procedure NativeTextEdges(Root:TDraftBox; out First,Last,Right:Integer);
var I,Base:Integer; Box:TDraftBox;
begin
  First:=MaxInt; Last:=0; Right:=0;
  { The children of the paragraph are aligned on line baselines. A lowered
    logo letter or a denominator inside a child is not a separate line. }
  for I:=0 to Root.Children.Count-1 do begin
    Box:=TDraftBox(Root.Children[I]);
    if (Box.W<=0) or (Box.H<=0) or ((Box.Text<>'') and (Trim(Box.Text)='')) then Continue;
    Base:=Box.Y+Box.Baseline; First:=Min(First,Base);
    if Base>Last then begin Last:=Base; Right:=Box.X+Box.W; end
    else if Base=Last then Right:=Max(Right,Box.X+Box.W);
  end;
end;
type
  { A large document can request pagination from its very first page reference.
    Keep the measurements between idle slices and release each paragraph tree. }
  TPageMeasurementJob=class(TPageMeasureSettings)
    Context:TTeXContext;
    HeadingSource:string;
    Design:TPageDesign;
    Size,Pass,Next,DeclarationVersion:Integer;
    Em:Double;
    Reuse,TwoColumns:Boolean;
    Doc:TTeXDocument;
    Draft:TParagraphDraft;
    Preview:TGeneratedPreview;
    Registry:TMacroRegistry;
    Styles:TTeXStyles;
    Shapes:TTextShapeCache;
    Pages:TSourcePages;
    Flow:TPageBlocks;
    Keys:TPageMeasureKeys;
    Cache:TPageMeasurementCache;
    TopSkip:TPageTopSkipLookup;
    Surface:TBitmap;
    procedure Prepare;
    function NeedsLayout(I:Integer):Boolean;
    function Measure(Canvas:TCanvas; I:Integer; Deadline:QWord):Boolean;
    function Advance(Canvas:TCanvas; Deadline:QWord):Boolean;
    destructor Destroy; override;
  end;
destructor TPageMeasurementJob.Destroy;
begin
  Preview.Free; Draft.Free; Styles.Free; Registry.Free; Surface.Free;
  inherited Destroy;
end;
procedure TPageMeasurementJob.Prepare;
var Points:Integer;
begin
  Doc:=Context.SourceDocument; Draft:=TParagraphDraft.Create; Preview:=TGeneratedPreview.Create(True);
  Registry:=TMacroRegistry.Create; Styles:=TTeXStyles.Create;
  Design:=PageDesign(Doc.Preamble,Engine); TwoColumns:=Design.Paper.TwoColumns;
  Points:=DocumentFontPoints(Doc.Preamble);
  Size:=Max(8,Round(Points*120*PageDesignScale/Max(1,PixelsPerInch)));
  Em:=Points*PagePixelsPerPoint;
  if Context.NativePageMeasurements=nil then Context.NativePageMeasurements:=TPageMeasurementCache.Create;
  Cache:=TPageMeasurementCache(Context.NativePageMeasurements);
  Reuse:=Cache.Matches(Directory,Engine,PixelsPerInch);
  TopSkip:=nil; if Context.TopSkipEventCount>0 then TopSkip:=@Context.PageTopSkipAt;
  SetLength(Pages,Doc.Blocks.Count); SetLength(Flow,Doc.Blocks.Count);
  SetLength(Keys,Doc.Blocks.Count);
  Draft.Context:=Context; Draft.Macros:=Registry; Draft.Directory:=Directory; Draft.TeXEngine:=Engine;
  Draft.PageLayout:=True; Draft.MeasureOnly:=True; Draft.HideEditingMarks:=True; Draft.HideEnvironmentCaptions:=True;
  Draft.DocumentFontSize:=Points;
  Draft.SourceFontName:=Context.SourceFontName; Draft.SourceFontPixels:=Context.SourceFontPixels;
end;
function TPageMeasurementJob.NeedsLayout(I:Integer):Boolean;
var Cmd:string; P,J:Integer; Previous,Current:TGeneratedRows;
begin
  if (Pass=0) or (Flow[I].Columns.Target<>Flow[I].Columns.Room) then Exit(True);
  if not Keys[I].UsesPages then Exit(False);
  Previous:=Keys[I].Contents;
  if (Previous=nil) or (Preview.FPending<>nil) then Exit(True);
  P:=1; SkipTeXSpace(Keys[I].Source,P); Cmd:=ReadTeXCommand(Keys[I].Source,P);
  if not IsContentsTeXCommand(Cmd) then Exit(True);
  Current:=NativeGeneratedRows(Cmd,Keys[I].Source,Context,Styles);
  if Length(Current)<>Length(Previous) then Exit(True);
  { Hyperlink offsets are refreshed by the visible preview. Here only the
    printed entries and their page numbers determine the line geometry. }
  for J:=0 to High(Current) do with Current[J] do
    if (Text<>Previous[J].Text) or (Page<>Previous[J].Page) or (LabelText<>Previous[J].LabelText) or
       (Bold<>Previous[J].Bold) or (Title<>Previous[J].Title) or (Leaders<>Previous[J].Leaders) or
       (Indent<>Previous[J].Indent) then Exit(True);
  Result:=False;
end;

function TPageMeasurementJob.Measure(Canvas:TCanvas; I:Integer; Deadline:QWord):Boolean;
var J,Width:Integer; StyleDeclarations:string; Tree:TMathNode; Reads:QWord;
begin
  Result:=True; J:=-1;
  if (Pass=0) and (Preview.FPending=nil) then begin
    Pages[I].Offset:=Doc.SourceOffset(I,0);
    with Keys[I] do begin
      Source:=Doc.Blocks[I]; Version:=DeclarationVersion;
      Kind:=PageKind(Source,Registry.Presentation,TwoColumns);
      Alignment:=Context.ParagraphAlignmentKeyAt(Pages[I].Offset);
      Counter:=Context.CounterEventBefore(Pages[I].Offset);
      SkipChanges:=Context.PageTopSkipChanges(Pages[I].Offset,Pages[I].Offset+Length(Source));
    end;
    if Reuse then J:=Cache.Lookup(I,Length(Keys),Keys[I]);
    if J<0 then Keys[I].Declarations:=TeXContextDeclarations(Keys[I].Source,False,True);
  end;
  if J>=0 then begin
    Keys[I].Declarations:=Cache.Keys[J].Declarations; Keys[I].UsesPages:=Cache.Keys[J].UsesPages;
    Keys[I].Contents:=Cache.Keys[J].Contents;
    Flow[I]:=Cache.Blocks[J];
  end else if NeedsLayout(I) then begin
    Reads:=Context.PageReads;
    Draft.HeadingContext:=HeadingSource;
    Flow[I].Kind:=Keys[I].Kind;
    Width:=Design.Width[Flow[I].Kind];
    Draft.Generated:=nil;
    if Preview.EnsureNative(Canvas,Doc.Blocks[I],Directory,Context,Width,Size,PageDesignScale,Em,Registry,Engine,Styles,Deadline) then begin
      if Preview.FPending<>nil then Exit(False);
      Draft.Generated:=Preview;
      Keys[I].Contents:=Preview.FMeasureRows;
    end;
    Tree:=ParseParagraph(Doc.Blocks[I],Registry);
    try
      Draft.ContextOffset:=Pages[I].Offset; Draft.ColumnRoom:=Flow[I].Columns.Target;
      Draft.Layout(Canvas,Tree,Width,True,Size,nil,Doc.Blocks[I],PageDesignScale,Em,Styles,nil,@Shapes);
      Draft.MeasurePageBlock(Flow[I]);
      if Registry.Presentation and (Length(Flow[I].Lines)=0) then Flow[I].NativeHeight:=0;
      ReadPageFloat(Doc.Blocks[I],Flow[I].FloatKind,Flow[I].Placement);
      { Include indirect references in macros, and ignore literal examples. }
      Keys[I].UsesPages:=(Reads<>Context.PageReads) or (Draft.Generated<>nil);
    finally Tree.Free; end;
  end;
  if Keys[I].Declarations<>'' then begin
    Registry.ApplyDefinitions(Keys[I].Declarations); Inc(DeclarationVersion);
    StyleDeclarations:=TeXContextDeclarations(Keys[I].Declarations);
    if StyleDeclarations<>'' then begin
      Styles.Apply(StyleDeclarations,True);
      HeadingSource:=HeadingSource+StyleDeclarations;
    end;
  end;
end;
function TPageMeasurementJob.Advance(Canvas:TCanvas; Deadline:QWord):Boolean;
var PageCount:Integer; Revision:QWord; Slots:TPageSlots; SourcePages:TSourcePages;
begin
  Result:=False;
  if Doc=nil then Prepare;
  if Canvas=nil then Canvas:=Surface.Canvas;
  { Contents page numbers can change their own line breaks. Repeat only
    generated blocks and page references after the first pass. }
  while Pass<4 do begin
    if (Next=0) and (Preview.FPending=nil) then begin
      Registry.Load(Doc.Preamble,Directory,Engine); Styles.Load(Doc.Preamble,Directory,Registry);
      HeadingSource:=Doc.Preamble; DeclarationVersion:=0;
    end;
    while Next<Doc.Blocks.Count do begin
      if not Measure(Canvas,Next,Deadline) then Exit;
      Inc(Next);
      if (Deadline<>0) and (GetTickCount64>=Deadline) then Exit;
    end;
    PageCount:=LayoutDocumentPages(Flow,Design.Settings,Pages,TopSkip,Slots,SourcePages);
    Revision:=Context.PageRevision; Context.SetNativePages(SourcePages,PageCount);
    if (Revision=Context.PageRevision) and (NextColumnFit(Flow)<0) then Break;
    Inc(Pass); Next:=0;
  end;
  Cache.Store(Keys,Flow);
  Cache.Directory:=Directory; Cache.Engine:=Engine; Cache.PixelsPerInch:=PixelsPerInch;
  if Design.Paper.TwoColumns then Context.NativePageWidth:=Design.Width[pkColumn]
  else Context.NativePageWidth:=Design.Width[pkBody];
  Result:=True;
end;
function RunPageMeasurements(Context:TTeXContext; Canvas:TCanvas; Deadline:QWord):Boolean;
begin
  Result:=False;
  if BuildingPages or (Context=nil) or (Context.NativePageJob=nil) then Exit;
  BuildingPages:=True;
  try
    try Result:=TPageMeasurementJob(Context.NativePageJob).Advance(Canvas,Deadline);
    except FreeAndNil(Context.NativePageJob); raise; end;
    if Result then FreeAndNil(Context.NativePageJob);
  finally BuildingPages:=False; end;
end;
function AdvanceNativePages(Context:TTeXContext; Deadline:QWord):Boolean;
begin Result:=RunPageMeasurements(Context,nil,Deadline); end;
procedure EnsureNativePages(Canvas:TCanvas; Context:TTeXContext; const Directory,Engine:string);
var Job:TPageMeasurementJob; Cache:TPageMeasurementCache; Resolution:Integer;
begin
  if (Context=nil) or BuildingPages or Context.NativePageLayout then Exit;
  { The document determines line lengths and page breaks even in continuous
    view. Resizing an editor or opening a nested box keeps the same map. }
  Resolution:=Canvas.Font.PixelsPerInch;
  Job:=TPageMeasurementJob(Context.NativePageJob);
  if (Job<>nil) and not Job.Matches(Directory,Engine,Resolution) then FreeAndNil(Context.NativePageJob);
  Cache:=TPageMeasurementCache(Context.NativePageMeasurements);
  if (Context.NativePageWidth>0) and (Cache<>nil) and Cache.Matches(Directory,Engine,Resolution) then Exit;
  if Context.NativePageJob=nil then begin
    Job:=TPageMeasurementJob.Create;
    try
      Job.Context:=Context; Job.Directory:=Directory; Job.Engine:=Engine;
      Job.PixelsPerInch:=Resolution;
      if Context.DeferNativePages then begin
        Job.Surface:=TBitmap.Create; Job.Surface.SetSize(1,1); Job.Surface.Canvas.Font.Assign(Canvas.Font);
      end;
      Context.NativePageJob:=Job;
    except Job.Free; raise; end;
  end;
  if not Context.DeferNativePages then RunPageMeasurements(Context,Canvas,0);
end;
type
  TNativeLayout=class
    Painter:TParagraphDraft;
    Numbers:TStringList;
    LinkMacros:TMacroRegistry;
    PendingRows:TGeneratedRows;
    Shapes:TTextShapeCache;
    TextStyle:TTeXTextStyle;
    NextRow,CursorY,LastBaseline,BaselineSkip:Integer;
    Rows:array of TNativeRow;
    Lines:TPageLines;
    Shifts:TPageShifts;
    LineEnds:array of Integer;
    Width,BaseHeight,Height,Size,First,Body,Gap,TopSkip,Inset:Integer;
    Scale,Em:Double;
    FullSource,Directory,Engine:string;
    Revision,PageRevision:QWord;
    Context:TTeXContext;
    destructor Destroy; override;
    procedure IndexRow(Row:TNativeRow; KeepBoxes:Boolean);
    procedure MapText(Preview:TGeneratedPreview; Compose:Boolean; Title:TDraftBox=nil);
    procedure Draw(Canvas:TCanvas; X,Y:Integer);
  end;
function TNativeRow.AlignBaselines:Integer;
  procedure Align(Box:TDraftBox; OnLast:Boolean; var Offset:Integer);
  var First,Last,Right:Integer;
  begin
    if Box=nil then Exit;
    NativeTextEdges(Box,First,Last,Right);
    if First=MaxInt then Exit;
    if Result=MaxInt then begin Result:=First; LastBaseline:=Last; end;
    if OnLast then Offset:=LastBaseline-First else Offset:=Result-First;
  end;
begin
  NativeTextEdges(Body,Result,LastBaseline,LastRight);
  Align(LabelBox,False,LabelShift); Align(PageBox,True,PageShift);
end;
destructor TNativeRow.Destroy;
begin Body.Free; LabelBox.Free; inherited; end;
destructor TNativeLayout.Destroy;
var Row:TNativeRow;
begin for Row in Rows do Row.Free; Numbers.Free; Painter.Free; LinkMacros.Free; inherited; end;
procedure TNativeLayout.IndexRow(Row:TNativeRow; KeepBoxes:Boolean);
var I,J,K,LineStart,Base,Y:Integer; Box:TDraftBox;
begin
  Row.FirstGroup:=Length(Lines); I:=0;
  { Line boxes can overlap vertically. Use the paragraph baselines and
    ignore zero-height style markers when measuring the line. }
  while I<Row.Body.Children.Count do begin
    Box:=TDraftBox(Row.Body.Children[I]);
    if Box.H<=0 then begin Inc(I); Continue; end;
    J:=Length(Lines); SetLength(Lines,J+1);
    LineStart:=I; Base:=Box.Y+Box.Baseline; Lines[J].Top:=Row.Origin+Box.Y;
    while I<Row.Body.Children.Count do begin
      Box:=TDraftBox(Row.Body.Children[I]);
      if Box.H>0 then begin
        if Box.Y+Box.Baseline<>Base then Break;
        Y:=Row.Origin+Box.Y;
        Lines[J].Top:=Min(Lines[J].Top,Y); Lines[J].Bottom:=Max(Lines[J].Bottom,Y+Box.H);
      end;
      Inc(I);
    end;
    if KeepBoxes then begin SetLength(LineEnds,J+1); LineEnds[J]:=I; end;
    for K:=LineStart to I-1 do begin
      Box:=TDraftBox(Row.Body.Children[K]);
      Painter.MeasurePageInk(Lines[J],Box,Row.Origin+Box.Y);
    end;
  end;
  if Length(Lines)=Row.FirstGroup then begin
    J:=Length(Lines); SetLength(Lines,J+1);
    Lines[J].Top:=Row.Origin+10; Lines[J].Bottom:=Row.Origin+Max(11,Row.BaseHeight-10);
  end;
  Row.LastGroup:=High(Lines);
end;
procedure TNativeLayout.MapText(Preview:TGeneratedPreview; Compose:Boolean; Title:TDraftBox);
var Last:TRect; Row:TNativeRow; SuppressGap:Boolean; Chars,Bytes,LinkCount,RowByte,RowChar:Integer;
  procedure Add(const Text:string; const R:TRect; Box:TDraftBox=nil);
  var Count,I,L,H:Integer;
  begin
    Count:=UTF8Length(Text); if Count=0 then Exit;
    if Compose then Preview.RenderedText:=Preview.RenderedText+Text;
    Inc(Bytes,Length(Text));
    if Chars+Count>Length(Preview.Characters) then SetLength(Preview.Characters,2*Chars+Count+128);
    for I:=0 to Count-1 do begin
      if (Box<>nil) and (Length(Box.Stops)=Count+1) then begin L:=Box.Stops[I]; H:=Box.Stops[I+1]; end
      else begin L:=Round(R.Width*I/Count); H:=Round(R.Width*(I+1)/Count); end;
      if Box<>nil then H:=Max(L+1,H);
      Preview.Characters[Chars].Left:=(R.Left+L)/Max(1,Width);
      Preview.Characters[Chars].Right:=(R.Left+H)/Max(1,Width);
      Preview.Characters[Chars].Top:=R.Top/Max(1,Height);
      Preview.Characters[Chars].Bottom:=R.Bottom/Max(1,Height);
      Inc(Chars);
    end;
  end;
  procedure Visit(Box:TDraftBox; X,Y,LineBase:Integer);
  var I:Integer; Bounds:TRect; Text:string; Gap:Char;
  begin
    Inc(X,Box.X); Inc(Y,Box.Y); Text:=Box.Text;
    if (Text<>'') and (Box.Children.Count=0) then begin
      Bounds:=Rect(X,Y,X+Box.W,Y+Box.H);
      if not SuppressGap and (Bytes>0) then begin
        { Repositioning a page changes the hit boxes, never the copied text. }
        Gap:=#0;
        if not Compose then begin
          if (Bytes<Length(Preview.RenderedText)) and (Preview.RenderedText[Bytes+1]<>Text[1]) then
            Gap:=Preview.RenderedText[Bytes+1];
        end else if (LineBase<>Last.Bottom) and (Text[1]<>#10) then Gap:=#10
        else if (Bounds.Left>Last.Right+Max(2,Box.H div 8)) and (Text[1]>' ') and
          (Preview.RenderedText[Bytes]>' ') then Gap:=' ';
        if Gap=#10 then Add(#10,Rect(0,0,0,0))
        else if Gap=' ' then Add(' ',Rect(Last.Right,Y,X,Y+Box.H));
      end;
      SuppressGap:=False; Add(Text,Bounds,Box);
      Last:=Rect(Bounds.Left,Bounds.Top,Bounds.Right,LineBase);
    end;
    for I:=0 to Box.Children.Count-1 do Visit(TDraftBox(Box.Children[I]),X,Y,LineBase);
  end;
  procedure VisitParagraph(Root:TDraftBox; X,Y:Integer);
  var I:Integer; Part:TDraftBox;
  begin
    for I:=0 to Root.Children.Count-1 do begin
      Part:=TDraftBox(Root.Children[I]); Visit(Part,X,Y,Y+Part.Y+Part.Baseline);
    end;
  end;
  procedure AddLink(const Bounds:TVectorImageBounds; Offset:Integer; const URI:string);
  begin
    if LinkCount=Length(Preview.Links) then SetLength(Preview.Links,2*LinkCount+16);
    Preview.Links[LinkCount].Page:=-1;
    Preview.Links[LinkCount].Bounds:=Bounds; Preview.Links[LinkCount].Offset:=Offset;
    Preview.Links[LinkCount].URI:=URI; Inc(LinkCount);
  end;
  procedure URLs(const Text:string);
  var P,A,I:Integer; Command,URI,Caption,Visible:string; R:TVectorImageBounds;
  begin
    if Text='' then Exit;
    P:=1; Visible:=Copy(Preview.RenderedText,RowByte+1,Bytes-RowByte);
    while P<=Length(Text) do begin
      if Text[P]<>'\' then begin Inc(P); Continue; end; Command:=ReadTeXCommand(Text,P);
      if (Command<>'url') and (Command<>'href') then Continue;
      URI:=ReadTeXGroup(Text,P,'{','}'); Caption:=URI;
      if Command='href' then Caption:=ReadTeXGroup(Text,P,'{','}');
      A:=Pos(Caption,Visible); if A=0 then Continue;
      I:=RowChar+UTF8Length(Copy(Visible,1,A-1));
      for R in Preview.SelectionBounds(I,I+UTF8Length(Caption)) do AddLink(R,-1,URI);
      Inc(RowChar,UTF8Length(Copy(Visible,1,A-1+Length(Caption))));
      Delete(Visible,1,A-1+Length(Caption));
    end;
  end;
var Bounds:TVectorImageBounds; I:Integer; Field:TDraftBox;
begin
  Chars:=0; Bytes:=0; LinkCount:=0;
  if Compose then Preview.RenderedText:='';
  Last:=Rect(0,0,0,0); SuppressGap:=True;
  if Title<>nil then for I:=0 to Title.Children.Count-1 do begin
    Field:=TDraftBox(Title.Children[I]);
    VisitParagraph(Field,Field.X,Field.Y);
  end;
  for Row in Rows do begin
    if Row.LabelBox<>nil then VisitParagraph(Row.LabelBox,Row.LabelX,Row.Y+Row.LabelShift);
    RowByte:=Bytes; RowChar:=Chars;
    VisitParagraph(Row.Body,Row.X,Row.Y); URLs(Row.LinkSource);
    if Row.PageBox<>nil then begin
      SuppressGap:=True; Add(#9,Rect(0,0,0,0));
      VisitParagraph(Row.PageBox,Row.PageX,Row.Y+Row.Height-Row.BaseHeight+Row.PageShift);
    end;
    Add(#10,Rect(0,0,0,0)); SuppressGap:=True;
    if Row.Target>=0 then begin
      Bounds.Left:=0; Bounds.Right:=1;
      Bounds.Top:=(Row.Y+Inset)/Max(1,Height); Bounds.Bottom:=(Row.Y+Row.Height-Inset)/Max(1,Height);
      AddLink(Bounds,Row.Target,'');
    end;
  end;
  SetLength(Preview.Characters,Chars); SetLength(Preview.Links,LinkCount);
end;
procedure TNativeLayout.Draw(Canvas:TCanvas; X,Y:Integer);
var Row:TNativeRow; Start,Stop,Baseline,Margin:Integer; Clip:TRect;
  procedure Paint(Box:TDraftBox; Left,Top:Integer);
  begin
    if Box<>nil then Painter.Paint(Canvas,nil,nil,X+Left,Y+Top,False,Box);
  end;
begin
  Clip:=Canvas.ClipRect;
  Margin:=Max(8,Round(Em));
  for Row in Rows do begin
    if Clip.Bottom>Clip.Top then begin
      if Y+Row.Y+Row.Height+Margin<Clip.Top then Continue;
      if Y+Row.Y-Margin>Clip.Bottom then Break;
    end;
    Paint(Row.Body,Row.X,Row.Y);
    Paint(Row.LabelBox,Row.LabelX,Row.Y+Row.LabelShift);
    Paint(Row.PageBox,Row.PageX,Row.Y+Row.Height-Row.BaseHeight+Row.PageShift);
    if Row.Leaders and (Row.PageBox<>nil) then begin
      Start:=X+Row.X+Row.LastRight+Round(Em*0.4); Stop:=X+Row.PageX-Round(Em*0.3);
      Baseline:=Y+Row.Y+Row.Height-Row.BaseHeight+Row.LastBaseline;
      Canvas.Pen.Color:=InkColor; Canvas.Pen.Width:=1;
      while Start<Stop do begin Canvas.Brush.Color:=InkColor; Canvas.FillRect(Rect(Start,Baseline-1,Start+2,Baseline+1)); Inc(Start,Max(3,Round(Em*0.45))); end;
    end;
  end;
end;
constructor TGeneratedPreview.Create(MeasureOnly:Boolean);
begin inherited Create; FMeasureOnly:=MeasureOnly; Surface:=TPreviewSurface.Create; FPicture:=TPicture.Create; end;
destructor TGeneratedPreview.Destroy;
begin FPending.Free; FNative.Free; Surface.Free; FPicture.Free; inherited Destroy; end;
function TGeneratedPreview.IsNative:Boolean;
begin Result:=FNative<>nil; end;
function TGeneratedPreview.NativeHeight:Integer;
begin if IsNative then Result:=TNativeLayout(FNative).BaseHeight else Result:=Height; end;
function TGeneratedPreview.PageLines:TPageLines;
begin if IsNative then Result:=TNativeLayout(FNative).Lines else Result:=nil; end;
procedure TGeneratedPreview.ScalePage(Factor:Double);
var Layout:TNativeLayout; Row:TNativeRow; I:Integer;
  procedure Pixel(var Value:Integer);
  begin Value:=Round(Value*Factor); end;
begin
  if not IsNative or (Factor=1) then Exit;
  Layout:=TNativeLayout(FNative);
  Pixel(Width); Pixel(Height); Pixel(Layout.Width); Pixel(Layout.Height); Pixel(Layout.BaseHeight); Pixel(Layout.Inset);
  Layout.Scale:=Layout.Scale*Factor; Layout.Em:=Layout.Em*Factor;
  ScalePageLines(Layout.Lines,Factor);
  if Layout.Numbers<>nil then for I:=0 to Layout.Numbers.Count-1 do
    TDraftBox(Layout.Numbers.Objects[I]).Scale(Factor);
  for Row in Layout.Rows do begin
    Row.Body.Scale(Factor);
    if Row.LabelBox<>nil then Row.LabelBox.Scale(Factor);
    Pixel(Row.X); Pixel(Row.Y); Pixel(Row.Origin); Pixel(Row.Height); Pixel(Row.BaseHeight);
    Pixel(Row.LabelX); Pixel(Row.PageX); Row.AlignBaselines;
  end;
end;
procedure TGeneratedPreview.Paginate(FirstRoom,BodyHeight,Gap,TopSkip:Integer);
var Layout:TNativeLayout; Shifts:TPageShifts; NewHeight:Integer;
begin
  if not IsNative then Exit; Layout:=TNativeLayout(FNative);
  if (Layout.First=FirstRoom) and (Layout.Body=BodyHeight) and (Layout.Gap=Gap) and (Layout.TopSkip=TopSkip) then Exit;
  NewHeight:=PaginateLines(Layout.Lines,Layout.BaseHeight,FirstRoom,BodyHeight,Gap,Shifts,TopSkip);
  PlacePageLines(Shifts,NewHeight);
  Layout.First:=FirstRoom; Layout.Body:=BodyHeight; Layout.Gap:=Gap; Layout.TopSkip:=TopSkip;
end;
procedure TGeneratedPreview.PlacePageLines(const Shifts:TPageShifts; NewHeight:Integer);
var Layout:TNativeLayout; I,J,Delta,After:Integer; Row:TNativeRow; Box:TDraftBox;
begin
  if not IsNative then Exit; Layout:=TNativeLayout(FNative);
  if Length(Shifts)<>Length(Layout.Lines) then Exit;
  if (Height=NewHeight) and SamePageShifts(Shifts,Layout.Shifts) then Exit;
  Height:=NewHeight; Layout.Height:=Height; Layout.Body:=-1;
  for Row in Layout.Rows do begin
    Row.Y:=Row.Origin+Shifts[Row.FirstGroup];
    Row.Height:=Row.BaseHeight+Shifts[Row.LastGroup]-Shifts[Row.FirstGroup];
    { Only a page break inside a wrapped row moves individual words. }
    for J:=Row.FirstGroup+1 to Row.LastGroup do begin
      Delta:=Shifts[J]-Shifts[Row.FirstGroup];
      if Layout.Shifts<>nil then Dec(Delta,Layout.Shifts[J]-Layout.Shifts[Row.FirstGroup]);
      if Delta=0 then Continue;
      After:=Layout.LineEnds[J];
      for I:=Layout.LineEnds[J-1] to After-1 do begin
        Box:=TDraftBox(Row.Body.Children[I]); Inc(Box.Y,Delta);
      end;
    end;
  end;
  Layout.Shifts:=Copy(Shifts);
  if not FMeasureOnly then Layout.MapText(Self,False);
end;
function TGeneratedPreview.EnsureNative(Canvas:TCanvas; const Text,Directory:string; Context:TTeXContext;
  LayoutWidth,FontSize:Integer; Scale,PixelsPerEm:Double; Macros:TMacroRegistry; const Engine:string;
  PreparedStyles:TTeXStyles; Deadline:QWord):Boolean;
var Layout:TNativeLayout; Data:TGeneratedRows; Item:TGeneratedRow; Row:TNativeRow;
    I,P,Y,Inset,LabelWidth,RightWidth,First,PreviousBaseline,BaselineSkip:Integer; Cmd,Value:string;
    RenderMacros:TMacroRegistry; Styles:TTeXStyles; Header:string; Reads:QWord;
  function Matches(Cached:TNativeLayout):Boolean;
  begin
    Result:=(Source=Text) and (Cached.Context=Context) and (Cached.Revision=Context.LayoutRevision) and
      (Cached.PageRevision=Context.PageRevision) and (Cached.FullSource=Context.Source) and
      (Cached.Directory=Directory) and (Cached.Engine=Engine) and (Cached.Width=LayoutWidth) and
      (Cached.Size=FontSize) and (Cached.Scale=Scale) and (Cached.Em=PixelsPerEm);
  end;
  function MakeBox(const Text:string; W:Integer; MeasureRight:Boolean=False):TDraftBox;
  var Tree:TMathNode; Draft:TParagraphDraft; InkRight:Integer;
  begin
    Draft:=Layout.Painter; Tree:=ParseParagraph(Text,RenderMacros);
    try Draft.Layout(Canvas,Tree,Max(80,W),True,FontSize,nil,Text,Scale,PixelsPerEm,Styles,@Layout.TextStyle,@Layout.Shapes);
    finally Tree.Free; end;
    if MeasureRight then InkRight:=Draft.ContentInkBounds.Right;
    Result:=Draft.DetachRootBox;
    Result.H:=Draft.Height;
    if MeasureRight then Result.W:=InkRight;
  end;
  function PageNumber(const Number:string):TDraftBox;
  var Index:Integer;
  begin
    { Page numbers are immutable. Their positions belong to the rows. }
    if Layout.Numbers=nil then begin
      Layout.Numbers:=TStringList.Create; Layout.Numbers.OwnsObjects:=True;
      Layout.Numbers.Sorted:=True; Layout.Numbers.CaseSensitive:=True;
    end;
    if Layout.Numbers.Find(Number,Index) then Exit(TDraftBox(Layout.Numbers.Objects[Index]));
    if FMeasureOnly then Layout.Numbers.Clear;
    Result:=MakeBox('\noindent '+Number,LayoutWidth,True);
    Layout.Numbers.AddObject(Number,Result);
  end;
begin
  Result:=False; if (Context=nil) or not IsGeneratedTeXBlock(Text) then Exit;
  P:=1; Cmd:='';
  while P<=Length(Text) do begin
    if Text[P]<>'\' then begin Inc(P); Continue; end; Cmd:=ReadTeXCommand(Text,P);
    if IsGeneratedTeXCommand(Cmd) then Break;
    ReadTeXGroup(Text,P,'{','}');
  end;
  if (Cmd='') or (Cmd='maketitle') then Exit; Result:=True;
  if IsContentsTeXCommand(Cmd) or HasPageReferences(Text) then
    EnsureNativePages(Canvas,Context,Directory,Engine);
  if IsNative and (PreparedStyles=nil) and Matches(TNativeLayout(FNative)) then Exit;
  { Edits and jumps to another contents list can interrupt an idle slice. }
  if (FPending<>nil) and not Matches(TNativeLayout(FPending)) then FreeAndNil(FPending);
  Styles:=PreparedStyles; if Styles=nil then Styles:=Context.Styles;
  Header:=Context.StylePreamble; if Header='' then Header:=Context.Source;
  Layout:=TNativeLayout(FPending); FPending:=nil;
  try
  if Layout=nil then begin
    FreeAndNil(FNative); FPNG:=''; FPicture.Clear; Surface.SetVector(nil,-1);
    Layout:=TNativeLayout.Create;
    Source:=Text; Layout.FullSource:=Context.Source;
    Layout.Directory:=Directory; Layout.Width:=LayoutWidth; Layout.Size:=FontSize; Layout.Scale:=Scale; Layout.Em:=PixelsPerEm;
    Layout.Engine:=Engine;
    Layout.Revision:=Context.LayoutRevision; Layout.PageRevision:=Context.PageRevision; Layout.Context:=Context;
    if not IsContentsTeXCommand(Cmd) and ((Macros=nil) or (Macros.Find('href')=nil) or (Macros.Find('url')=nil)) then begin
      if Macros<>nil then Layout.LinkMacros:=Macros.Clone else Layout.LinkMacros:=TMacroRegistry.Create;
      { Keep bibliography links local to the preview. }
      Layout.LinkMacros.InstallPackagePreview('hyperref','hyperref.sty');
    end;
    { The finished rows only need their boxes. Reuse the layout state and
      font metrics for all labels, entries and page numbers. }
    Layout.Painter:=TParagraphDraft.Create;
    with Layout.Painter do begin
      HeadingContext:=Header; DocumentFontSize:=Round(PixelsPerEm/Max(0.01,Scale)*72.27/120);
      TeXEngine:=Engine; HideEditingMarks:=True; SuppressParagraphIndent:=True; MeasureOnly:=True;
    end;
    Layout.Painter.Context:=Context; Layout.Painter.Directory:=Directory;
    Layout.LastBaseline:=-1;
    Layout.PendingRows:=NativeGeneratedRows(Cmd,Text,Context,Styles);
    FMeasureRows:=nil;
    if FMeasureOnly and (PreparedStyles<>nil) and IsContentsTeXCommand(Cmd) then FMeasureRows:=Layout.PendingRows;
    SetLength(Layout.Rows,Length(Layout.PendingRows));
  end;
  RenderMacros:=Layout.LinkMacros; if RenderMacros=nil then RenderMacros:=Macros;
  Layout.Painter.Macros:=RenderMacros;
  if Layout.NextRow=0 then begin
    Layout.TextStyle:=InitialTextStyle(Header,Directory,Engine,RenderMacros);
    if IsContentsTeXCommand(Cmd) then
      Layout.BaselineSkip:=Round(TextBaselineDistance(Layout.TextStyle,0,0)*PixelsPerEm/Max(1,Layout.TextStyle.Points));
  end;
  Reads:=Context.PageReads;
  Data:=Layout.PendingRows; Y:=Layout.CursorY; PreviousBaseline:=Layout.LastBaseline; BaselineSkip:=Layout.BaselineSkip;
  for I:=Layout.NextRow to High(Data) do begin
    Item:=Data[I]; Row:=TNativeRow.Create; Layout.Rows[I]:=Row;
    Row.Target:=Item.Offset; Row.Leaders:=Item.Leaders;
    Inset:=Round(Item.Indent*PixelsPerEm); LabelWidth:=0; RightWidth:=0;
    if Item.LabelText<>'' then begin
      Value:=Item.LabelText; if Item.Bold then Value:='\textbf{'+Value+'}';
      Row.LabelBox:=MakeBox('\noindent '+Value,LayoutWidth,True);
      LabelWidth:=Max(Round(PixelsPerEm*1.5),Row.LabelBox.W-10+Round(PixelsPerEm*0.5));
      Row.Height:=Row.LabelBox.H;
      Row.LabelX:=Inset;
    end;
    if (Item.Page<>'') or IsContentsTeXCommand(Cmd) and not Item.Title then begin
      Value:=Item.Page; if Value='' then Value:='?'; if Item.Bold then Value:='\textbf{'+Value+'}';
      Row.PageBox:=PageNumber(Value);
      RightWidth:=Max(Round(PixelsPerEm*2),Row.PageBox.W);
      Row.PageX:=LayoutWidth-Row.PageBox.W-10; Row.Height:=Max(Row.Height,Row.PageBox.H);
    end;
    Value:=Item.Text; if Value='' then Value:='~';
    if Item.Bold then Value:='\textbf{'+Value+'}';
    if not Item.Title then Value:='\noindent\raggedright '+Value;
    if (Pos('\url',Value)>0) or (Pos('\href',Value)>0) then Row.LinkSource:=Value;
    Row.Body:=MakeBox(Value,LayoutWidth-Inset-LabelWidth-RightWidth); Row.X:=Inset+LabelWidth;
    First:=Row.AlignBaselines;
    if Item.Bold then Inc(Y,Round(PixelsPerEm));
    Row.Origin:=Y; if not Item.Title then Dec(Row.Origin,10);
    { Separate row drafts still share TeX's baseline glue, even when a short
      caption is empty and only its number and page are printed. }
    if not Item.Title and (BaselineSkip>0) and (PreviousBaseline>=0) and (First<>MaxInt) then
      Row.Origin:=Max(Row.Origin,PreviousBaseline+BaselineSkip-First);
    Row.Y:=Row.Origin; Row.Height:=Max(Row.Height,Row.Body.H); Row.BaseHeight:=Row.Height;
    Y:=Row.Origin+Row.Height; if not Item.Title then Dec(Y,10);
    if not Item.Title and not IsContentsTeXCommand(Cmd) then Inc(Y,Round(PixelsPerEm*0.4));
    if Item.Title then Inc(Y,Round(PixelsPerEm*0.2));
    if Row.LastBaseline>0 then PreviousBaseline:=Row.Origin+Row.LastBaseline;
    Layout.IndexRow(Row,not FMeasureOnly);
    if FMeasureOnly then begin
      { A title containing its own page references depends on more than the
        page printed beside it. Remeasure those contents on the next pass. }
      if Context.PageReads<>Reads then FMeasureRows:=nil;
      FreeAndNil(Layout.Rows[I]);
    end;
    if (Deadline<>0) and (I<High(Data)) and (GetTickCount64>=Deadline) then begin
      Layout.NextRow:=I+1; Layout.CursorY:=Y; Layout.LastBaseline:=PreviousBaseline;
      FPending:=Layout; Layout:=nil; Exit;
    end;
  end;
  Layout.PendingRows:=nil; Layout.Shapes:=nil;
  if FMeasureOnly then Layout.Rows:=nil;
  Width:=LayoutWidth; Height:=Max(28,Y+10); Layout.Height:=Height; Layout.BaseHeight:=Height;
  Layout.First:=Low(Integer); Layout.Inset:=10;
  if not FMeasureOnly then Layout.MapText(Self,True);
  FNative:=Layout; Layout:=nil;
  finally Layout.Free; end;
end;
procedure TGeneratedPreview.LoadTextLayout(const XML:string; Page:Integer);
var Layout:TTeXLayout; Bitmap:TBitmap; Glyph:TTeXGlyph; Previous:TRect; I:Integer; Native:TVectorLink;
  procedure Add(const Value:string; const Bounds:TRect);
  var N:Integer;
  begin
    RenderedText:=RenderedText+Value; N:=Length(Characters); SetLength(Characters,N+1);
    Characters[N].Left:=Bounds.Left/Max(1,Layout.Width); Characters[N].Right:=Bounds.Right/Max(1,Layout.Width);
    Characters[N].Top:=Bounds.Top/Max(1,Layout.Height); Characters[N].Bottom:=Bounds.Bottom/Max(1,Layout.Height);
  end;
begin
  if XML='' then Exit; Layout:=TTeXLayout.Create; Bitmap:=TBitmap.Create;
  try
    Bitmap.SetSize(1,1); Layout.Load(XML,Page,Bitmap.Canvas); Previous:=Rect(0,0,0,0);
    for Glyph in Layout.Glyphs do begin
      if RenderedText<>'' then begin
        if Abs(Glyph.Bounds.Top+Glyph.Bounds.Height*0.8-Previous.Top-Previous.Height*0.8)>Max(2,Previous.Height*0.4) then
          Add(#10,Rect(0,0,0,0))
        else if (Glyph.Bounds.Left-Previous.Right>Max(2,Previous.Height*0.12)) and
          not (RenderedText[Length(RenderedText)] in [' ',#10]) and (Glyph.Text<>' ') then
          Add(' ',Rect(Previous.Right,Glyph.Bounds.Top,Glyph.Bounds.Left,Glyph.Bounds.Bottom));
      end;
      Add(Glyph.Text,Glyph.Bounds); Previous:=Glyph.Bounds;
    end;
    for Native in Layout.Links do begin
      I:=Length(Links); SetLength(Links,I+1); Links[I].Bounds:=Native.Bounds; Links[I].Offset:=-1;
      Links[I].Page:=Native.Page; Links[I].URI:=Native.URI;
    end;
  finally Bitmap.Free; Layout.Free; end;
end;
procedure TGeneratedPreview.IndexTitle(const Text:string; Box:TObject);
var Layout:TNativeLayout;
begin
  if FMeasureOnly or not (Box is TDraftBox) then Exit;
  { The paragraph already owns and paints the title. Keep a normalized
    text map for selection and copying, without another copy of its glyphs. }
  FreeAndNil(FNative); FreeAndNil(FPending); FPNG:=''; FPicture.Clear; Surface.SetVector(nil,-1);
  Source:=Text; Width:=0; Height:=0;
  Layout:=TNativeLayout.Create;
  try
    Layout.Width:=TDraftBox(Box).W; Layout.Height:=TDraftBox(Box).H;
    Layout.MapText(Self,True,TDraftBox(Box));
  finally Layout.Free; end;
end;
procedure TGeneratedPreview.Load(Image:TPreviewImage; const Text:string; Context:TTeXContext; const LayoutXML:string; LayoutPage:Integer);
var Doc:TTeXDocument; Entries:TOutlineEntries; I,P,A:Integer; Command,Caption,Key,LabelText:string; Native:TVectorLink;
  procedure Link(const Text:string; Offset:Integer; WholeLine:Boolean);
  var Matches:TVectorImageRegions; Match:TVectorImageBounds; N,P,First:Integer;
  begin
    if (Offset<0) or (Text='') then Exit;
    if Surface.VectorDocument<>nil then Matches:=Surface.VectorDocument.FindText(Surface.VectorPage,Text)
    else begin
      Matches:=nil; P:=Pos(Text,RenderedText);
      if P>0 then begin First:=UTF8Length(Copy(RenderedText,1,P-1)); Matches:=SelectionBounds(First,First+UTF8Length(Text)); end;
    end;
    for Match in Matches do begin
      N:=Length(Links); SetLength(Links,N+1); Links[N].Bounds:=Match; Links[N].Offset:=Offset; Links[N].Page:=-1;
      if WholeLine then begin Links[N].Bounds.Left:=0; Links[N].Bounds.Right:=1; end;
    end;
  end;
begin
  FreeAndNil(FNative);
  Source:=Text; Width:=Image.PreviewWidth; Height:=Image.PreviewHeight;
  FPNG:=Image.PNGData; FPicture.Clear; Links:=nil; RenderedText:=''; Characters:=nil;
  Surface.SetVector(Image.Surface.VectorDocument,Image.Surface.VectorPage);
  Surface.ContainsPictures:=Image.Surface.ContainsPictures;
  if Surface.VectorDocument<>nil then begin
    Characters:=Surface.VectorDocument.TextLayout(Surface.VectorPage,RenderedText);
    for Native in Surface.VectorDocument.PageLinks(Surface.VectorPage) do begin
      I:=Length(Links); SetLength(Links,I+1); Links[I].Bounds:=Native.Bounds; Links[I].Offset:=-1;
      Links[I].Page:=Native.Page; Links[I].URI:=Native.URI;
    end;
  end;
  if RenderedText='' then LoadTextLayout(LayoutXML,LayoutPage);
  if Context=nil then Exit;
  if Pos('\maketitle',Text)>0 then Exit;
  if Pos('\tableofcontents',Text)>0 then begin
    Doc:=Context.SourceDocument; Entries:=DocumentOutlineEntries(Doc.Blocks,Doc.Preamble,Context.ActiveSource);
    for I:=0 to High(Entries) do if Entries[I].Group=0 then begin
      Caption:=Entries[I].Caption; P:=1;
      while P<=Length(Caption) do begin
        if Caption[P]<>'\' then begin Inc(P); Continue; end;
        A:=P; Command:=ReadTeXCommand(Caption,P);
        if Command='label' then ReadLabelKey(Caption,P)
        else if Command='index' then ReadTeXGroup(Caption,P,'{','}');
        if Command='LaTeX' then Delete(Caption,A,1)
        else begin Delete(Caption,A,P-A); P:=A; end;
      end;
      Caption:=StringReplace(Caption,'~',' ',[rfReplaceAll]);
      Caption:=Trim(StringReplace(StringReplace(Caption,'{','',[rfReplaceAll]),'}','',[rfReplaceAll]));
      Link(Caption,Doc.SourceOffset(Entries[I].BlockIndex,Entries[I].Offset),True);
    end;
  end else begin
    { Keep the labels and order chosen by BibTeX/Biber, rather than listing
      database keys as if they were formatted bibliography entries. }
    P:=1; I:=0;
    while P<=Length(Context.GeneratedBibliography) do begin
      if Context.GeneratedBibliography[P]<>'\' then begin Inc(P); Continue; end;
      Command:=ReadTeXCommand(Context.GeneratedBibliography,P);
      if (Command<>'bibitem') and (Command<>'entry') then Continue;
      Key:=ReadBibItem(Context.GeneratedBibliography,P,LabelText,@I);
      Link('['+LabelText+']',Context.Bibliography.CitationOffset(Key),True);
    end;
  end;
end;
function TGeneratedPreview.Hit(X,Y:Double):Integer;
var I:Integer; R:TVectorImageBounds; Distance,Best,DX,DY:Double;
begin
  Result:=0; Best:=MaxDouble;
  for I:=0 to Min(High(Characters),UTF8Length(RenderedText)-1) do begin
    R:=Characters[I]; if (R.Right<=R.Left) or (R.Bottom<=R.Top) then Continue;
    DX:=Max(R.Left-X,Max(X-R.Right,0)); DY:=Max(R.Top-Y,Max(Y-R.Bottom,0)); Distance:=DY*DY*100+DX*DX;
    if Distance<Best then begin
      Best:=Distance; Result:=I; if X>(R.Left+R.Right)/2 then Inc(Result);
    end;
  end;
end;
function TGeneratedPreview.SelectedText(First,Last:Integer):string;
begin Result:=UTF8Copy(RenderedText,Min(First,Last)+1,Abs(Last-First)); end;
function TGeneratedPreview.SelectionBounds(First,Last:Integer):TVectorImageRegions;
var I,N,Swap:Integer; R:TVectorImageBounds;
begin
  Result:=nil; if First>Last then begin Swap:=First; First:=Last; Last:=Swap; end;
  for I:=Max(0,First) to Min(Last-1,High(Characters)) do begin
    R:=Characters[I]; if (R.Right<=R.Left) or (R.Bottom<=R.Top) then Continue;
    N:=Length(Result);
    if (N>0) and (Abs(Result[N-1].Top-R.Top)<0.003) and (Abs(Result[N-1].Bottom-R.Bottom)<0.003) then
      Result[N-1].Right:=Max(Result[N-1].Right,R.Right)
    else begin SetLength(Result,N+1); Result[N]:=R; end;
  end;
end;
procedure TGeneratedPreview.Draw(Canvas:TCanvas; const Bounds:TRect);
var Stream:TMemoryStream;
begin
  if IsNative then begin TNativeLayout(FNative).Draw(Canvas,Bounds.Left,Bounds.Top); Exit; end;
  if Surface.DrawVector(Canvas,Bounds) then Exit;
  if (FPicture.Width=0) and (FPNG<>'') then begin
    Stream:=TMemoryStream.Create;
    try Stream.WriteBuffer(FPNG[1],Length(FPNG)); Stream.Position:=0; FPicture.LoadFromStream(Stream);
    finally Stream.Free; end;
  end;
  Surface.Draw(Canvas,Bounds,FPicture);
end;
end.
