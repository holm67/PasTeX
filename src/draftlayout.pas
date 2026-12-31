unit DraftLayout;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$codepage utf8}{$modeswitch advancedrecords}{$modeswitch nestedprocvars}
interface
uses TeXDimensions, MathCommands, Classes, SysUtils, Types, Math, Graphics, Contnrs, LazUTF8, MathModel, TeXLayout, PreviewImage, GeneratedPreview, ParagraphModel, TeXMacros, TeXContext, TeXBibliography, UITheme, TeXFonts, TeXTextMetrics, TeXGlyphs, TeXFontData, TeXFontShapes, TeXLineBreak, TeXHyphenation, FigureRasters, MathSpacing, TeXTables, VectorPreview, TeXStyles, TeXTextStyle, TeXUnicode, DiagramArrows, NativePagination, NativeFloats, TeXSectioning, TeXFontConfig, BeamerModel, BeamerOverlays, BeamerTheme;
const CircledNumberShape=26;
type
  TDraftImage=class
  private
    FAsset:string;
  public
    References:Integer;
    NaturalWidth,NaturalHeight:Double;
    Raster:TFigureRaster;
    Picture:TPicture;
    Surface:TPreviewSurface;
    constructor Create(KeepColors:Boolean=True);
    destructor Destroy; override;
    procedure Retain;
    procedure Release;
  end;
  TDraftRegion = record
    ID,FirstChar,CharCount,Baseline,DefinitionOffset:Integer;
    Slide,Column:Word;
    Bounds:TRect;
    { Transformed text keeps local stops along its original baseline. }
    AxisX,AxisY:SmallInt;
    AxisWidth:Word;
    DefinitionArgument:ShortInt;
    SourceMapped:Boolean;
    Stops:TCharStops;
    function CaretX(Position:Integer):Integer; inline;
    function CaretPoint(Position:Integer):TPoint;
    procedure CaretLine(Position:Integer; out A,B:TPoint);
    function TextPosition(X,Y:Integer):Integer;
    function SelectedBounds(First,Last:Integer):TRect;
  end;
  TDraftRegions = array of TDraftRegion;
  TDraftLink=record Bounds:TRect; Offset,ID:Integer; end;
  TDraftLinks=array of TDraftLink;
  TDraftSourceToggle=record
    Bounds,PreviewBounds:TRect;
    Offset:Integer;
    Formula,Expanded:Boolean;
  end;
  TDraftSourceToggles=array of TDraftSourceToggle;
  { Most boxes contain text or glue. Allocate painting details only for
    decorated boxes, generated content and anchored previews. }
  TDraftArtwork = class
    Anchor,ImageBounds:TRect;
    ImageWidth,LeftWidth,RightWidth,RuleY:Integer;
    AccentWidth,AccentHeight,AccentVariant:Integer;
    BoxTitleHeight,BoxInnerArc:Integer;
    BoxTitleColor:TColor;
    Image:TDraftImage;
    Generated:TGeneratedPreview;
    OwnGenerated:Boolean;
    destructor Destroy; override;
  end;
  TDraftBox = class
  private
    FArtwork:TDraftArtwork;
    FOutlines:array[0..2] of Integer;
    function GetPicture:TPicture; inline;
    function GetSurface:TPreviewSurface; inline;
    function GetGlyph(Slot:Integer):Integer; inline;
    procedure SetGlyph(Slot,Index:Integer);
    procedure ReleaseRun;
  public
    X,Y,W,H,Baseline,ID,FirstChar,Size,BreakPenalty,BreakGap,LinkOffset,DefinitionArgument,DefinitionOffset,Slide:Integer;
    PixelHeight,CharCount,ToggleOffset,Row,Col,Shape,InkAbove,InkBelow:Integer;
    Color,FillColor:TColor;
    ItalicKern:Single;
    Text,GlyphText,FontName,TextFont,TextOutlineFont,TextFeatures:string;
    {$IFDEF LCLwin32}MathGlyphs:TMathGlyphIndices;{$ENDIF}
    TextRun:TTeXTextRun;
    TextEm,GlueStretch,GlueShrink,HyphenWidth:Double;
    Stops:TCharStops;
    MarginAnchor:TDraftBox;
    Children:TNodeChildren;
    Lines:array of record A,B:TPoint; Width:Integer; end;
    MathBreaks:array of record Offset,Child,Penalty:Integer; Glue:Boolean; end;
    MathGlues:array of record Offset,Child:Integer; Stretch,Shrink:Double; end;
    PagePenalty,PageAdjustment,WordFactor,WidthFraction,ShiftFraction:SmallInt;
    FontStyle:TFontStyles;
    StretchOrder,ShrinkOrder:TGlueOrder;
    Leader:Byte;
    HasInkMetric,ReusableWord,MiddleDelimiter,KeepGlue:Boolean;
    BreakAfter,Hyphenated,Nonbreaking,InterCharacterGlue,MathGlue,LinePenalty,KeepWithNext:Boolean;
    HasPageAdjustment,VerticalBoundary,VerticalAdjustment,ProtectedSkip,VerticalAnchor,StartsPageLine:Boolean;
    Anchored,Cached,InlineFlow,SourceMapped,DiagramContent,TextMonospaced,NoHyphenation,ParagraphContent:Boolean;
    CodeText,CodeComment,CodeBackground,ToggleFormula,Covered,ClipChildren:Boolean;
    function Art:TDraftArtwork;
    procedure SetFrame(Stroke:Integer);
    constructor Create;
    destructor Destroy; override;
    procedure SetAtomicStops(Count:Integer);
    procedure MeasureWidth(Value:Double); inline;
    function NaturalWidth:Double; inline;
    function LineAdvance:Double; inline;
    procedure SetTextStops;
    procedure OffsetChildren(DX,DY:Integer; First:Integer=0);
    procedure Scale(Factor:Double);
    property Picture:TPicture read GetPicture;
    property Surface:TPreviewSurface read GetSurface;
    property Glyph:Integer index 0 read GetGlyph write SetGlyph;
    property LeftGlyph:Integer index 1 read GetGlyph write SetGlyph;
    property RightGlyph:Integer index 2 read GetGlyph write SetGlyph;
  end;
  TTextShapeCache=array of record
    Family,Series,Shape,Encoding,FileName:string;
    Points,Effective:Double;
  end;
  PTextShapeCache=^TTextShapeCache;
  TParagraphEdit=(peRebuild,peReparse,peWord);
  TInlineRun=record
    First:TDraftBox;
    ID,Size,Count,Start,Finish:Integer;
    Natural:array of Integer;
  end;
  TNativeBoxMode=(nbParagraph,nbText,nbMath);
  TParagraphDraft = class
  private
    FCanvas,FLayoutCanvas:TCanvas;
    FPaintClip:TRect;
    FPaintOrigin:TPoint;
    FRoot,FTitle:TDraftBox;
    FInlineRuns:array of TInlineRun;
    FReusableWords:Boolean;
    FWordRegistryRevision:QWord;
    FLayout:TTeXLayout;
    FSource:string;
    FScale,FEmFactor,FPointPixels:Double;
    FNodes:TList;
    FFieldIndex:TMathFieldIndex;
    FRegions:TDraftRegions;
    FLinks:TDraftLinks;
    FSourceToggles:TDraftSourceToggles;
    FSourceMapPending,FInheritedContext,FVerticalBox,FInTitle:Boolean;
    FControlSourceBase,FRegionHint:Integer;
    FTextShapes:TTextShapeCache;
    FMacroScopes:TList;
    FSurface:TPreviewSurface;
    FPicture:TPicture;
    FImages:array[0..3] of TDraftImage;
    FDefaultFont,FMathStyle:string;
    FTextStyle:TTeXTextStyle;
    FTextStyleDepth:Integer;
    FDefaultStyle:TFontStyles;
    FDefaultColor:TColor;
    FDefaultHeight:Integer;
    FMathLeaf,FDisplayMath,FCodeLeaf,FCramped:Boolean;
    FDisplayBody:TMathNode;
    FEmptyMetrics:array of record
      Name:string; Style:TFontStyles; Pixels,Height,Baseline:Integer;
    end;
    FEquationCounter,FMathWidth,FLineWidth,FExpansionDepth,FExpansionBudget,FNoteDepth:Integer;
    FExpansionLimit:PInteger;
    FExpansionTemplate:TMathNode;
    FExpansionSource:string;
    FExpansionRevision:QWord;
    FMathSize:TTeXMathSize;
    FMathBaseSize:Integer;
    FSymbolMetrics:array[5..10] of TTeXFontMetric;
    FInHeading:Boolean;
    FStyles,FBaseStyles:TTeXStyles;
    FStyleContext,FStyleDirectory:string;
    FStyleRegistryRevision:QWord;
    FCounterContext:TTeXContext;
    FPageOrigins,FPageGroups:array of Integer;
    FFirstMargin:Integer;
    FPageLines:TPageLines;
    FPageSpaces:TPageLineSpaces;
    FPageContributions:TPageLineContributions;
    FTextEdges:TPageTextEdges;
    FColumnMeasure:TColumnMeasure;
    FFirstTextBox,FLastTextBox,FLastTextBottom:Integer;
    FTrailingPageSpace:TPageSpace;
    FBaseHeight:Integer;
    FAppliedPageShifts:TPageShifts;
    FEditingSpaceID,FEditingSpaceHeight,FEditingSpaceLine,FEditingSpaceSlide:Integer;
    FEditingSpaceBounds:TRect;
    FBeamerTheme:TBeamerTheme;
    FBeamerThemeOwner:Boolean;
    FBeamerContext:string;
    FBeamerRevision:QWord;
    FBeamerProjection:TBeamerProjection;
    FEditingGeometry:array of record Box:TDraftBox; Y,H,Baseline,TitleHeight:Integer; end;
    procedure RestoreEditingSpace;
    procedure InheritDraft(Child:TParagraphDraft);
    function DetachContent(Width:Integer):TDraftBox;
    function ExpandedMacro(Node:TMathNode; Size:Integer):TDraftBox;
    function ExpandCommand(Node:TMathNode; MathMode:Boolean):TMathNode;
    function PackageBox(Node:TMathNode; Size:Integer):TDraftBox;
    function HorizontalBox(Field:TMathNode; ScriptSize:Boolean):TDraftBox;
    function BarBox(Body:TDraftBox; ID:Integer; Overline,InText:Boolean):TDraftBox;
    function NativeBox(Node:TMathNode; Size:Integer; Mode:TNativeBoxMode=nbParagraph):TDraftBox;
    function DraftLengths(Em,LineWidth,PixelsPerPoint:Double):TLengthContext;
    function DraftDimension(const Value:string; Em,LineWidth:Double; Fallback:Integer; PixelsPerPoint:Double):Integer;
    function BoxDimension(const Value:string; Box:TDraftBox; Size,LineWidth,Default:Integer; Vertical:Boolean=False):Integer;
    procedure PositionParagraphBox(Box,Body:TDraftBox; Size:Integer; const Position,Inner,HeightSpec:string);
    function DiagonalBox(Node:TMathNode; Size:Integer):TDraftBox;
    function AnchorFor(ID:Integer):Integer;
    function FieldByID(ID:Integer):TMathNode;
    procedure UseTextFamily;
    procedure TextAttributes(out Family,Series,Shape:string);
    function TextFontShape(const Family,Series,Shape:string; Points:Double; const Encoding:string; Effective:PDouble=nil):string;
    function TextGlyph(Box:TDraftBox; Code:Integer; Literal:Boolean=False):Integer;
    function RunGlyph(Box:TDraftBox; Index:Integer):Integer; inline;
    function ShapeWord(Box:TDraftBox; const Text:string; Font:TTeXFontMetric=nil):TTeXTextRun;
    procedure ShapeTextBox(Box:TDraftBox);
    function OutlinesReady(Box:TDraftBox):Boolean;
    function EditingCaption(const Name:string):TDraftBox;
    procedure FormulaEnvironmentCaptions(Box:TDraftBox; Node:TMathNode);
    function TextSymbolBox(Node:TMathNode; Size:Integer):TDraftBox;
    function MathGlyphBox(Index,ID,Size,CharCount:Integer; OperatorGlyph:Boolean=False):TDraftBox;
    function PackageGlyphBox(Node:TMathNode; Size:Integer; MathMode:Boolean=False):TDraftBox;
    function WidgetSymbolBox(Node:TMathNode; Size:Integer; const Symbol,Face:string):TDraftBox;
    function BraceBox(Node:TMathNode; Size:Integer):TDraftBox;
    function TextAccentBox(Node:TMathNode; Size:Integer):TDraftBox;
    procedure StyleBox(Box:TDraftBox; Index:Integer);
    function FormulaBox(Node:TMathNode; Size:Integer; RowPenalty:Integer=10000; DisplayOffset:PInteger=nil):TDraftBox;
    function EquationTag(Body:TMathNode; Size,Offset,First,After,Row:Integer; Numbered:Boolean):TDraftBox;
    function SourcePreviewBox(Node:TMathNode; Preview,Code:TDraftBox; Inline:Boolean; Padding:Integer=4):TDraftBox;
    function ProseSourceBox(Node:TMathNode; Size,Width:Integer):TDraftBox;
    function GridBox(Node:TMathNode; Size:Integer; Kind:TMathGridKind; const Columns:string='';
      Anchor:Char='c'; OuterLevel:Integer=0; Display:TMathNode=nil; RowPenalty:Integer=10000):TDraftBox;
    function ArrayBox(Node:TMathNode; Size:Integer; Kind:TMathGridKind):TDraftBox;
    procedure SelectBoxFont(Box:TDraftBox);
    function Leaf(const S:string; ID,Size,FirstChar:Integer):TDraftBox;
    function TextBox(Node:TMathNode; Size:Integer):TDraftBox;
    function TableBox(Node:TMathNode; Size:Integer; out PreSkip,PostSkip:Integer):TDraftBox;
    function ImageDocument(const Key,Path:string):IVectorDocument;
    function CachedImage(const Key:string):TDraftImage;
    procedure CacheImage(const Key:string; Image:TDraftImage);
    procedure TransformBox(var Body:TDraftBox; Size:Integer; const Name,Option,Second:string; Centered:Boolean=False);
    function FigureBox(Node:TMathNode; Size:Integer):TDraftBox;
    function PDFPagesBox(Node:TMathNode; Size:Integer):TDraftBox;
    function LogoBox(Node:TMathNode; Size:Integer):TDraftBox;
    function LabelBox(Node:TMathNode; Size:Integer):TDraftBox;
    function DefinitionBox(Node:TMathNode; Size,Width:Integer):TDraftBox;
    function DiagramBox(Node:TMathNode; Size,Width:Integer):TDraftBox;
    procedure AddSourceControl(Box:TDraftBox; PreviewBottom,Offset:Integer; Expanded,Formula:Boolean);
    procedure ClearBoxIDs(Box:TDraftBox);
    function VerbatimBox(Node:TMathNode; Size:Integer; out LastBaseline:Integer):TDraftBox;
    procedure AppendListing(Box:TDraftBox);
    function InlineCodeBox(Node:TMathNode; Size:Integer):TDraftBox;
    function MultipleColumns(Node:TMathNode; Size,Width:Integer; out Skip,Depth:Integer):TDraftBox;
    function EnvironmentBox(Node:TMathNode; Size,Width:Integer):TDraftBox;
    function PresentationTheme:TBeamerTheme;
    function BeamerContent(Node:TMathNode; Width:Integer; const Style:string=''; Color:TColor=clNone; MeasureOnly:Boolean=False):TDraftBox;
    function BeamerBox(Node:TMathNode; Size,Width,Slide:Integer):TDraftBox;
    function BeamerTitlePage(Width:Integer):TDraftBox;
    function VerticalSpaceBox(Node:TMathNode; Size,Pixels:Integer; const Dimension:TSpaceDimension):TDraftBox;
    function GeneratedBox(Node:TMathNode; Width:Integer):TDraftBox;
    function TitleBox(Node:TMathNode; Size,Width:Integer):TDraftBox;
    function MathBox(Node:TMathNode; Size:Integer):TDraftBox;
    function HorizontalSpaceBox(Node:TMathNode; Size:Integer; const Space:THorizontalSpace; InMath:Boolean):TDraftBox;
    function MathBoxContent(Node:TMathNode; Size:Integer):TDraftBox;
    function ModularBox(Node:TMathNode; Size:Integer; const Command:string):TDraftBox;
    function FractionBox(Node:TMathNode; First,Size:Integer):TDraftBox;
    function StyledChild(Node:TMathNode; Level:Integer; Cramped:Boolean; Display:Boolean=False):TDraftBox;
    function ScriptBox(Node:TMathNode):TDraftBox;
    function MathSymbols(Level:Integer):TTeXFontMetric;
    function MathPixels(Size:Integer):Double;
    function ScriptSpacePixels:Double;
    function MathExtent(Box:TDraftBox; Above:Boolean):Double;
    procedure PositionScripts(Base,Upper,Lower:TDraftBox; Size:Integer; Character:Boolean);
    function MathFontPoints(Level:Integer):Integer;
    function MathFontSize(Level:Integer):Integer;
    function MathChoiceArgument(Node:TMathNode; Level:Integer; Display:Boolean):TMathNode;
    procedure UseOperatorFont;
    function MathFontGlyph(const Token:string):Integer;
    function MathTextBox(Node:TMathNode; Size:Integer):TDraftBox;
    function MeasureEm(Size:Integer):Double;
    function ExtensionEm:Double; inline;
    function NullDelimiterPixels:Double;
    function MathQuad(Size:Integer):Double;
    function ExtensionParameter(Index:Integer; Default:Double):Double;
    function InkTop(Box:TDraftBox):Integer;
    function InkBottom(Box:TDraftBox):Integer;
    function DelimitedBox(Body:TDraftBox; const Left,Right:string; Size,ID:Integer;
      Stretch:Boolean=True; Minimum:Double=0; OmitNull:Boolean=False):TDraftBox;
    function SymbolFont(const Font:string):string;
    function DelimiterKind(const Token:string):string;
    function SingleDelimiter(Node:TMathNode; const Token:string; Size:Integer; Height:Double):TDraftBox;
    function SequenceBox(Node:TMathNode; First,Last,Size:Integer; LeadingOrd:Boolean=False;
      const SmashSides:string=''):TDraftBox;
    procedure UpdateSourceMap;
    procedure BuildSourceMap;
    procedure CodeStops(Box:TDraftBox; var Stops:TCharStops);
    function GetRegions:TDraftRegions;
    function GetLinks:TDraftLinks;
    function GetSourceToggles:TDraftSourceToggles;
    procedure Collect(Box:TDraftBox; X,Y,Slide:Integer; var RegionCount,LinkCount,ToggleCount:Integer);
    procedure MergeWordRegions(RegionCount:Integer);
    function PaintColor(Value:TColor):TColor;
    procedure DrawBox(Box:TDraftBox; X,Y:Integer);
  public
    Context:TTeXContext;
    ContextOffset,SourceBase:Integer;
    Macros:TMacroRegistry;
    HeadingContext:string;
    TeXEngine:string;
    Directory:string;
    DocumentFontSize:Integer;
    SourceFontName:string;
    SourceFontPixels:Integer;
    ShowDiagramSource:Boolean;
    ShowSourceControls,OverlaySourceControls:Boolean;
    PreserveColors:Boolean;
    HideEditingMarks,HideEnvironmentCaptions:Boolean;
    ActiveGridTail:Integer;
    PageLayout,MeasureOnly,DeferSourceMap:Boolean;
    PageDisplayScale:Double;
    ColumnRoom:Integer;
    SuppressParagraphIndent:Boolean;
    DiagramSitePrefix:string;
    Generated:TGeneratedPreview;
    TableCellLayout,HboxLayout:Boolean;
    StyleSeed:TTeXStyles;
    TextStyleSeed:TTeXTextStyle;
    TextColorSeed:TColor;
    SourceHover:TPoint;
    PinnedSourceOffset:Integer;
    Height:Integer;
    destructor Destroy; override;
    property RootBox:TDraftBox read FRoot;
    property NativeTitle:TDraftBox read FTitle;
    property SourceText:string read FSource;
    property Regions:TDraftRegions read GetRegions;
    property FieldLookup:TMathFieldIndex read FFieldIndex;
    property Links:TDraftLinks read GetLinks;
    property SourceToggles:TDraftSourceToggles read GetSourceToggles;
    function DetachRootBox:TDraftBox;
    function ContentInkBounds:TRect;
    function MarginBounds:TRect;
    function PageLines:TPageLines;
    procedure MeasurePageInk(var Line:TPageLine; Box:TDraftBox; Y:Integer);
    procedure MeasurePageBlock(var Block:TPageBlock);
    procedure ScalePage;
    procedure PlacePageLines(const Shifts:TPageShifts; NewHeight:Integer);
    property NativeHeight:Integer read FBaseHeight;
    function SourceControlVisible(const Toggle:TDraftSourceToggle):Boolean;
    function SourcePreviewAt(const Position:TPoint):TMathNode;
    function SetEditingSpace(AnchorID,Space:Integer; Slide:Integer=0):Boolean;
    property EditingSpaceBounds:TRect read FEditingSpaceBounds;
    property EditingSpaceLine:Integer read FEditingSpaceLine;
    procedure PaintSourceControls(Canvas:TCanvas; OffsetX:Integer=0; OffsetY:Integer=0);
    property Styles:TTeXStyles read FStyles;
    function CanReflow(Registry:TMacroRegistry):Boolean;
    procedure Layout(Canvas:TCanvas; Node:TMathNode; Width:Integer; Paragraph:Boolean; FontSize:Integer=12;
      Previous:TTeXLayout=nil; const Source:string=''; Scale:Double=1; PixelsPerEm:Double=0;
      PreparedStyles:TTeXStyles=nil; PreparedTextStyle:PTeXTextStyle=nil; PreparedShapes:PTextShapeCache=nil;
      Edit:TParagraphEdit=peRebuild);
    procedure Paint(Canvas:TCanvas; Surface:TPreviewSurface=nil; Picture:TPicture=nil; OffsetX:Integer=0; OffsetY:Integer=0; DrawControls:Boolean=True; Fragment:TDraftBox=nil);
  end;
function FieldByteOffset(const Text:string; Position:Integer):Integer;
function FieldCharOffset(const Text:string; Offset:Integer):Integer;
implementation
uses TeXDocument, TeXInputs, NativeTeXGlyphs, CommandDefinition, TeXPackagePreview, DiagramPreview, CommutativeDiagrams, SourceStyle, TikZModel, ListingCode, TeXPreambleCommands, PDFInclusion, TeXDocumentMetrics, OpenTypeShaping, LCLIntf, TeXColors, TeXLists, SourceBuffers, BoxTransforms;
const GraphicBoxShape=27;
type TGraphicBox=class(TDraftBox)
  Transform:TBoxTransform;
end;
{ A weak index of images held by live layouts. Only the drafts and boxes
  own references, so closing a document releases its image data. }
threadvar LiveImages:TStringList;

function AdvanceField(const Text:string; Start,Count:Integer):Integer; inline;
begin
  if Count<=0 then Exit(Start);
  if Count>=Length(Text)-Start then Exit(Length(Text));
  Result:=UTF8CodepointToByteIndex(PChar(Text)+Start,Length(Text)-Start,Count);
  if Result<0 then Result:=Length(Text) else Inc(Result,Start);
end;
function FieldByteOffset(const Text:string; Position:Integer):Integer;
begin Result:=AdvanceField(Text,0,Position); end;
function FieldCharOffset(const Text:string; Offset:Integer):Integer;
begin Result:=UTF8Length(PChar(Text),EnsureRange(Offset,0,Length(Text))); end;
function TDraftRegion.CaretX(Position:Integer):Integer;
begin
  if AxisWidth<>0 then Exit(CaretPoint(Position).X);
  Position:=EnsureRange(Position,0,CharCount);
  if Position<Length(Stops) then Result:=Bounds.Left+Stops[Position]
  else Result:=Bounds.Left+Round(Double(Bounds.Width)*Position/Max(1,CharCount));
end;
function TDraftRegion.CaretPoint(Position:Integer):TPoint;
var U:Double;
begin
  if AxisWidth=0 then Exit(Point(CaretX(Position),(Bounds.Top+Bounds.Bottom) div 2));
  Position:=EnsureRange(Position,0,CharCount);
  if Position<Length(Stops) then U:=Stops[Position]/AxisWidth else U:=Position/Max(1,CharCount);
  Result:=Point(Round((Bounds.Left+Bounds.Right)/2+AxisX*(U-0.5)),
    Round((Bounds.Top+Bounds.Bottom)/2+AxisY*(U-0.5)));
end;
procedure TDraftRegion.CaretLine(Position:Integer; out A,B:TPoint);
var P:TPoint; DX,DY:Integer;
begin
  P:=CaretPoint(Position);
  if AxisWidth=0 then begin A:=Point(P.X,Bounds.Top); B:=Point(P.X,Bounds.Bottom); Exit; end;
  DX:=Bounds.Width-Abs(AxisX); DY:=Bounds.Height-Abs(AxisY);
  if AxisY>0 then DX:=-DX;
  if AxisX<0 then DY:=-DY;
  A:=Point(P.X-DX div 2,P.Y-DY div 2); B:=Point(A.X+DX,A.Y+DY);
end;
function TDraftRegion.TextPosition(X,Y:Integer):Integer;
var D:Double;
begin
  if AxisWidth=0 then Exit(X-Bounds.Left);
  D:=Sqr(Double(AxisX))+Sqr(Double(AxisY));
  if D=0 then Exit(0);
  Result:=Round(AxisWidth*(0.5+((X-(Bounds.Left+Bounds.Right)/2)*AxisX+
    (Y-(Bounds.Top+Bounds.Bottom)/2)*AxisY)/D));
end;
function TDraftRegion.SelectedBounds(First,Last:Integer):TRect;
var A,B,C,D:TPoint;
begin
  if AxisWidth=0 then Exit(Rect(CaretX(First),Bounds.Top,CaretX(Last),Bounds.Bottom));
  CaretLine(First,A,B); CaretLine(Last,C,D);
  Result:=Rect(Min(Min(A.X,B.X),Min(C.X,D.X)),Min(Min(A.Y,B.Y),Min(C.Y,D.Y)),
    Max(Max(A.X,B.X),Max(C.X,D.X)),Max(Max(A.Y,B.Y),Max(C.Y,D.Y)));
end;
constructor TDraftImage.Create(KeepColors:Boolean);
begin
  inherited Create; References:=1; Picture:=TPicture.Create;
  Surface:=TPreviewSurface.Create; Surface.PreserveColors:=KeepColors;
end;
destructor TDraftImage.Destroy;
var I:Integer;
begin
  if (FAsset<>'') and (LiveImages<>nil) then begin
    I:=LiveImages.IndexOf(FAsset); if I>=0 then LiveImages.Delete(I);
    if LiveImages.Count=0 then FreeAndNil(LiveImages);
  end;
  Raster.Free; Surface.Free; Picture.Free; inherited Destroy;
end;
procedure TDraftImage.Retain;
begin Inc(References); end;
procedure TDraftImage.Release;
begin Dec(References); if References=0 then Free; end;
destructor TDraftArtwork.Destroy;
begin
  if Image<>nil then Image.Release;
  if OwnGenerated then Generated.Free;
  inherited Destroy;
end;
function TDraftBox.Art:TDraftArtwork;
begin
  if FArtwork=nil then begin
    FArtwork:=TDraftArtwork.Create;
    FArtwork.BoxTitleColor:=clNone;
  end;
  Result:=FArtwork;
end;
procedure TDraftBox.SetFrame(Stroke:Integer);
var I:Integer;
begin
  Shape:=9; Lines:=nil;
  if Stroke<=0 then Exit;
  Art.AccentHeight:=Stroke;
  SetLength(Lines,4);
  Lines[0].A:=Point(0,0); Lines[1].A:=Point(W,0);
  Lines[2].A:=Point(W,H); Lines[3].A:=Point(0,H);
  for I:=0 to 3 do Lines[I].B:=Lines[(I+1) mod 4].A;
end;
function TDraftBox.GetPicture:TPicture;
begin if (FArtwork=nil) or (FArtwork.Image=nil) then Exit(nil); Result:=FArtwork.Image.Picture; end;
function TDraftBox.GetSurface:TPreviewSurface;
begin if (FArtwork=nil) or (FArtwork.Image=nil) then Exit(nil); Result:=FArtwork.Image.Surface; end;
constructor TDraftBox.Create;
begin
  inherited Create;
  FillChar(FOutlines,SizeOf(FOutlines),$FF);
  FillColor:=clNone; ToggleOffset:=-1;
  DefinitionArgument:=-1; LinkOffset:=-1; ID:=-1; CharCount:=-1;
end;
function TDraftBox.GetGlyph(Slot:Integer):Integer;
begin Result:=FOutlines[Slot]; end;
procedure TDraftBox.SetGlyph(Slot,Index:Integer);
begin
  ReleaseTeXGlyph(FOutlines[Slot]); FOutlines[Slot]:=Index; RetainTeXGlyph(Index);
end;
procedure TDraftBox.ReleaseRun;
var I:Integer;
begin
  for I:=0 to High(TextRun.Glyphs) do ReleaseTeXGlyph(TextRun.Glyphs[I].Outline-1);
  TextRun.Glyphs:=nil; TextRun.Prepared:=False; TextRun.WidgetFallback:=False;
end;
destructor TDraftBox.Destroy;
var I:Integer;
begin
  ReleaseRun;
  for I:=0 to High(FOutlines) do ReleaseTeXGlyph(FOutlines[I]);
  FArtwork.Free; Children.Clear; inherited Destroy;
end;
{ Accumulate subpixel advances through nested lists. Raster bounds and caret
  stops stay integral, including after justification. }
procedure TDraftBox.MeasureWidth(Value:Double);
begin
  W:=Round(Value); WidthFraction:=Round((Value-W)*32768);
end;
function TDraftBox.NaturalWidth:Double;
begin Result:=W+WidthFraction/32768; end;
function TDraftBox.LineAdvance:Double;
begin
  Result:=NaturalWidth;
  if TextRun.Valid and not Cached and (W=Round(TextRun.Width*TextEm)) then
    Result:=TextRun.Width*TextEm;
end;
procedure TDraftBox.SetAtomicStops(Count:Integer);
begin
  CharCount:=Count; AtomicTextStops(Stops,Count,W);
end;
procedure TDraftBox.SetTextStops;
var I:Integer;
begin
  SetLength(Stops,Length(TextRun.Stops));
  for I:=0 to High(Stops) do Stops[I]:=Round(TextRun.Stops[I]*TextEm);
  TextRun.Stops:=nil;
end;
procedure TDraftBox.OffsetChildren(DX,DY:Integer; First:Integer);
var I:Integer; Child:TDraftBox;
begin
  if (DX=0) and (DY=0) then Exit;
  for I:=First to Children.Count-1 do begin
    Child:=TDraftBox(Children[I]); Inc(Child.X,DX); Inc(Child.Y,DY);
  end;
end;
procedure TDraftBox.Scale(Factor:Double);
var I:Integer;
  procedure Pixel(var Value:Integer);
  begin Value:=Round(Value*Factor); end;
  procedure Bounds(var Value:TRect);
  begin Pixel(Value.Left); Pixel(Value.Top); Pixel(Value.Right); Pixel(Value.Bottom); end;
begin
  if Factor=1 then Exit;
  if Shape=GraphicBoxShape then with TGraphicBox(Self).Transform do begin DX*=Factor; DY*=Factor; end;
  { Keep adjacent faces on one baseline after rounding to display pixels. }
  Baseline:=Round((Int64(Y)+Baseline)*Factor)-Round(Y*Factor);
  Pixel(X); Pixel(Y); MeasureWidth(NaturalWidth*Factor); Pixel(H);
  if Size>0 then Size:=Max(1,Round(Size*Factor));
  if PixelHeight>0 then PixelHeight:=Max(1,Round(PixelHeight*Factor));
  Pixel(InkAbove); Pixel(InkBelow);
  if FArtwork<>nil then with FArtwork do begin
    Bounds(Anchor); Pixel(ImageWidth); Pixel(RuleY); Pixel(AccentWidth); Pixel(AccentHeight);
    Pixel(BoxTitleHeight); Pixel(BoxInnerArc); Pixel(LeftWidth); Pixel(RightWidth);
    if Generated<>nil then Generated.ScalePage(Factor);
  end;
  TextEm:=TextEm*Factor; HyphenWidth:=HyphenWidth*Factor; ItalicKern:=ItalicKern*Factor;
  if StretchOrder=goNormal then GlueStretch:=GlueStretch*Factor;
  if ShrinkOrder=goNormal then GlueShrink:=GlueShrink*Factor;
  for I:=0 to High(Stops) do Pixel(Stops[I]);
  for I:=0 to High(Lines) do begin Pixel(Lines[I].A.X); Pixel(Lines[I].A.Y); Pixel(Lines[I].B.X); Pixel(Lines[I].B.Y); Pixel(Lines[I].Width); end;
  for I:=0 to High(MathBreaks) do Pixel(MathBreaks[I].Offset);
  for I:=0 to High(MathGlues) do begin
    Pixel(MathGlues[I].Offset); MathGlues[I].Stretch:=MathGlues[I].Stretch*Factor; MathGlues[I].Shrink:=MathGlues[I].Shrink*Factor;
  end;
  for I:=0 to Children.Count-1 do TDraftBox(Children[I]).Scale(Factor);
end;
destructor TParagraphDraft.Destroy;
var I:Integer;
begin
  if FBeamerThemeOwner then FBeamerTheme.Free;
  FExpansionTemplate.Free; FCounterContext.Free; FStyles.Free; FBaseStyles.Free; FFieldIndex.Free; FNodes.Free; FRoot.Free;
  for I:=0 to High(FImages) do if FImages[I]<>nil then FImages[I].Release;
  inherited Destroy;
end;
function TParagraphDraft.DetachRootBox:TDraftBox;
begin Result:=FRoot; FRoot:=nil; FTitle:=nil; end;
procedure TParagraphDraft.InheritDraft(Child:TParagraphDraft);
begin
  Child.Macros:=Macros; Child.Directory:=Directory; Child.TeXEngine:=TeXEngine;
  Child.Context:=Context; Child.ContextOffset:=ContextOffset; Child.HeadingContext:=HeadingContext; Child.FInheritedContext:=True;
  Child.StyleSeed:=FStyles; Child.TextStyleSeed:=FTextStyle; Child.TextColorSeed:=FDefaultColor;
  Child.SourceFontName:=SourceFontName; Child.SourceFontPixels:=SourceFontPixels;
  Child.HideEditingMarks:=HideEditingMarks; Child.ShowSourceControls:=ShowSourceControls;
  Child.HideEnvironmentCaptions:=HideEnvironmentCaptions; Child.OverlaySourceControls:=OverlaySourceControls;
  Child.FControlSourceBase:=FControlSourceBase; Child.FLineWidth:=FLineWidth;
  Child.FExpansionDepth:=FExpansionDepth; Child.FExpansionLimit:=FExpansionLimit;
  Child.FNoteDepth:=FNoteDepth; Child.FInTitle:=FInTitle;
  Child.DocumentFontSize:=DocumentFontSize; Child.PreserveColors:=PreserveColors;
  Child.FBeamerTheme:=FBeamerTheme; Child.FBeamerProjection:=FBeamerProjection;
  Child.SuppressParagraphIndent:=True;
  { The enclosing draft builds source regions after positioning the child. }
  Child.MeasureOnly:=True;
end;
type
  TRunningRule=class(TDraftBox)
    AutoWidth,AutoHeight,AutoDepth:Boolean;
  end;

function HasLineBaseline(B:TDraftBox):Boolean;
begin
  { A discarded leading or trailing space still carries caret metrics. }
  Result:=(B.H>0) and ((B.Children.Count>0) or (B.Shape<>0) or
    ((B.W>0) and (Trim(B.Text)<>'')) or
    (B.HasInkMetric and ((B.InkAbove>0) or (B.InkBelow>0))));
end;
function TParagraphDraft.DetachContent(Width:Integer):TDraftBox;
var I,NextX:Integer; B,Ink:TDraftBox; HaveBaseline:Boolean; Advance:Double;
begin
  Advance:=0; NextX:=0;
  Result:=DetachRootBox; Result.ParagraphContent:=True; Result.H:=Max(0,Height-20); HaveBaseline:=False;
  for I:=0 to Result.Children.Count-1 do begin
    B:=TDraftBox(Result.Children[I]); Dec(B.X,10); Dec(B.Y,10);
    if HboxLayout and (Width<0) then begin
      if B.X<>NextX then Advance:=B.X;
      NextX:=B.X+B.W; B.X:=Round(Advance);
      Advance+=B.LineAdvance;
    end else if not FVerticalBox then Result.W:=Max(Result.W,B.X+B.W);
    if FVerticalBox and not B.VerticalAnchor then begin
      if (B is TRunningRule) and TRunningRule(B).AutoWidth then begin
        B.W:=Result.W; TDraftBox(B.Children[0]).W:=B.W;
      end;
      if B.VerticalAdjustment then begin
        HaveBaseline:=True; Result.InkBelow:=0;
      end else if HasLineBaseline(B) or B.HasInkMetric then begin
        Result.InkBelow:=Result.H-B.Y-B.Baseline;
        if not HaveBaseline then begin Result.Baseline:=B.Y+B.Baseline; HaveBaseline:=True; end;
      end;
    end else if not HaveBaseline and HasLineBaseline(B) then begin
      Result.Baseline:=B.Y+B.Baseline; HaveBaseline:=True;
    end;
  end;
  if Width>=0 then Result.W:=Width
  else if HboxLayout then Result.MeasureWidth(Advance);
  if HboxLayout then for I:=0 to Result.Children.Count-1 do begin
    B:=TDraftBox(Result.Children[I]);
    if not (B is TRunningRule) then Continue;
    Ink:=TDraftBox(B.Children[0]);
    if TRunningRule(B).AutoHeight then begin Inc(B.H,B.Y); B.Baseline:=Result.Baseline; B.Y:=0; end;
    if TRunningRule(B).AutoDepth then B.H:=Result.H-B.Y;
    Ink.H:=B.H;
  end;
end;
type
  TPageRow=class(TDraftBox)
    RowStart:Integer;
  end;
  TColumnBox=class(TDraftBox)
    Number:Word;
  end;
  TListItemBox=class(TDraftBox)
    Above:TPageFlex;
  end;
  TDisplayRow=class(TPageRow)
    Above,Below:TPageFlex;
  end;
  TLongTableRow=class(TPageRow)
    Head,Foot,HeadCopy,FootCopy:TDraftBox;
    procedure PlaceRepeats(First,Last:Boolean);
  end;

procedure TLongTableRow.PlaceRepeats(First,Last:Boolean);
  procedure ShowBand(Band:TDraftBox; var Instance:TDraftBox; Visible:Boolean; Top:Integer);
  begin
    if Band=nil then Exit;
    if Visible and (Instance=nil) then begin
      { Page breaks reuse the scaled cells, rules and glyphs. }
      Instance:=TDraftBox.Create; Children.Add(Instance);
      Instance.Children.OwnsObjects:=False; Instance.Children.Add(Band);
      Instance.Y:=Top-Band.Y; Instance.H:=Band.H;
    end;
    if Instance<>nil then Instance.Covered:=not Visible;
  end;
begin
  if Head<>nil then ShowBand(Head,HeadCopy,First,-Head.H);
  ShowBand(Foot,FootCopy,Last,H);
end;
function TParagraphDraft.PageLines:TPageLines;
var I,J,Index:Integer; Box:TDraftBox; PreviousDisplay:TDisplayRow; Adjusted,AfterSkip:Boolean;
    Field:TMathNode; LastChar,LastByte:Integer;
  function FirstSource(Part:TDraftBox):Integer;
  var Node:TMathNode; K:Integer;
  begin
    Result:=MaxInt;
    if Part is TPageRow then Exit(TPageRow(Part).RowStart);
    Node:=FieldByID(Part.ID);
    if Node<>nil then begin
      { Consecutive boxes usually walk the same UTF-8 field in source order. }
      if (Node<>Field) or (Part.FirstChar<LastChar) then begin
        Field:=Node; LastChar:=0; LastByte:=0;
      end;
      LastByte:=AdvanceField(Node.Text,LastByte,Part.FirstChar-LastChar);
      LastChar:=Max(0,Part.FirstChar);
      Result:=MathSourceOffset(Node)+LastByte;
      Node:=Node.Parent;
      while Node<>nil do begin
        if Node.Kind in [mkFormula,mkDiagram] then Result:=Node.SourceStart;
        Node:=Node.Parent;
      end;
    end;
    for K:=0 to Part.Children.Count-1 do Result:=Min(Result,FirstSource(TDraftBox(Part.Children[K])));
  end;
begin
  if (Generated<>nil) and Generated.IsNative and IsGeneratedTeXBlock(FSource) then Exit(Generated.PageLines);
  if (Length(FPageOrigins)=0) and (FRoot<>nil) then begin
    SetLength(FPageOrigins,FRoot.Children.Count); SetLength(FPageGroups,FRoot.Children.Count);
    Adjusted:=False; AfterSkip:=False;
    Field:=nil; LastChar:=0; LastByte:=0; PreviousDisplay:=nil;
    for I:=0 to FRoot.Children.Count-1 do begin
      Box:=TDraftBox(FRoot.Children[I]); FPageOrigins[I]:=Box.Y;
      if Box.VerticalAdjustment and not Box.InlineFlow then begin
        Index:=0;
        if Box.ProtectedSkip and (Box.ID>=0) then begin
          Index:=FirstSource(Box); if Index=MaxInt then Index:=0;
        end;
        FTrailingPageSpace.Append(Box.BreakGap,Box.ProtectedSkip,Index);
        AfterSkip:=True; FPageGroups[I]:=High(FPageLines); Continue;
      end;
      if Box.VerticalAnchor then begin FPageGroups[I]:=High(FPageLines); Continue; end;
      if Box.MarginAnchor<>nil then begin FPageGroups[I]:=-1; Continue; end;
      J:=High(FPageLines);
      if (J<0) or (not Box.VerticalBoundary and (Box.StartsPageLine or AfterSkip or FPageLines[J].BoundaryOnly or
         (Box.Y>FPageLines[J].Bottom) or ((Box.Y=FPageLines[J].Bottom) and
          not (Box.HasInkMetric and (Box.H=0) and (Box.W=0))))) then begin
        Inc(J); SetLength(FPageLines,J+1); FPageLines[J].Top:=Box.Y; FPageLines[J].SourceOffset:=MaxInt;
        if (PreviousDisplay<>nil) and not (Box is TLongTableRow) then FPageLines[J].AddFlex(PreviousDisplay.Below);
        PreviousDisplay:=nil;
        FPageLines[J].BoundaryOnly:=Box.VerticalBoundary; FPageLines[J].Bottom:=Box.Y; Adjusted:=False;
        if AfterSkip then begin
          Index:=Length(FPageSpaces); SetLength(FPageSpaces,Index+1);
          FPageSpaces[Index].Index:=J; FPageSpaces[Index].Space:=FTrailingPageSpace;
          FTrailingPageSpace:=Default(TPageSpace); AfterSkip:=False;
        end;
      end;
      if Box.VerticalBoundary and (Box.PageAdjustment<=PageEjectPenalty) and not FPageLines[J].BoundaryOnly then begin
        FTrailingPageSpace:=Default(TPageSpace); AfterSkip:=False;
      end;
      if not Box.VerticalBoundary then begin
        FPageLines[J].Bottom:=Max(FPageLines[J].Bottom,Box.Y+Max(1,Box.H));
        MeasurePageInk(FPageLines[J],Box,Box.Y);
      end;
      FPageLines[J].SourceOffset:=Min(FPageLines[J].SourceOffset,FirstSource(Box));
      FPageLines[J].Slide:=EnsureRange(Box.Slide,0,High(Word));
      if Box is TListItemBox then FPageLines[J].AddFlex(TListItemBox(Box).Above)
      else if Box is TDisplayRow then begin
        PreviousDisplay:=TDisplayRow(Box);
        FPageLines[J].AddFlex(PreviousDisplay.Above);
      end;
      if Box is TLongTableRow then with TLongTableRow(Box) do begin
        if Head<>nil then FPageLines[J].RepeatHead:=Min(Head.H,High(Word));
        if Foot<>nil then FPageLines[J].RepeatFoot:=EnsureRange(Foot.Baseline,0,High(Word));
      end;
      FPageLines[J].KeepWithNext:=FPageLines[J].KeepWithNext or Box.KeepWithNext;
      if Box.HasPageAdjustment then begin
        if Adjusted or (FPageLines[J].BreakPenalty<=PageEjectPenalty) then
          FPageLines[J].BreakPenalty:=Min(FPageLines[J].BreakPenalty,Box.PageAdjustment)
        else FPageLines[J].BreakPenalty:=Box.PageAdjustment;
        Adjusted:=True;
      end;
      if Box.PagePenalty<=PageEjectPenalty then FPageLines[J].BreakPenalty:=Min(FPageLines[J].BreakPenalty,Box.PagePenalty)
      else if not Adjusted and (Box.PagePenalty<>0) then FPageLines[J].BreakPenalty:=Box.PagePenalty;
      FPageGroups[I]:=J;
    end;
    for I:=0 to High(FPageLines) do if FPageLines[I].SourceOffset=MaxInt then begin
      if I=0 then FPageLines[I].SourceOffset:=0 else FPageLines[I].SourceOffset:=FPageLines[I-1].SourceOffset;
    end;
    for I:=0 to High(FPageGroups) do if FPageGroups[I]<0 then begin
      Box:=TDraftBox(FRoot.Children[I]);
      if (Box.VerticalAdjustment or Box.VerticalAnchor) and (Length(FPageLines)>0) then FPageGroups[I]:=0
      else begin
        J:=FRoot.Children.IndexOf(Box.MarginAnchor);
        if J>=0 then FPageGroups[I]:=FPageGroups[J];
      end;
    end;
    for I:=0 to High(FPageContributions) do with FPageContributions[I] do begin
      First:=FPageGroups[First]; After:=FPageGroups[After-1]+1;
    end;
  end;
  Result:=FPageLines;
end;
procedure TParagraphDraft.MeasurePageInk(var Line:TPageLine; Box:TDraftBox; Y:Integer);
begin
  if Box.H>0 then Line.MeasureInk(Y+InkTop(Box),Y+Box.Baseline);
end;
procedure TParagraphDraft.MeasurePageBlock(var Block:TPageBlock);
begin
  { Pagination owns the shifts. The measured geometry stays read-only until
    the next layout replaces the arrays. }
  Block.Lines:=PageLines; Block.NativeHeight:=FBaseHeight;
  Block.Spaces:=FPageSpaces; Block.TrailingSpace:=FTrailingPageSpace;
  Block.Contributions:=FPageContributions;
  Block.TextEdges:=FTextEdges; Block.Columns:=FColumnMeasure;
  if Block.TextEdges.StartsText then
    Block.TextEdges.StartsText:=(Length(Block.Lines)>0) and
      (FPageGroups[FFirstTextBox]=Ord(Block.Lines[0].BoundaryOnly));
  if Block.TextEdges.EndsText then begin
    Block.TextEdges.EndsText:=FPageGroups[FLastTextBox]=High(Block.Lines);
    if Block.TextEdges.EndsText then
      Block.TextEdges.EndOffset:=FLastTextBottom-Max(Block.NativeHeight,Block.Lines[High(Block.Lines)].Bottom);
  end;
end;
procedure TParagraphDraft.ScalePage;
var I:Integer; Factor:Double;
begin
  Factor:=PageDisplayScale;
  if (Factor<=0) or (Factor=1) or (FRoot=nil) then Exit;
  FRoot.Scale(Factor);
  { The editor's ten-pixel gutter stays outside the printed text area. }
  FRoot.OffsetChildren(10-Round(10*Factor),0);
  for I:=0 to High(FPageOrigins) do FPageOrigins[I]:=TDraftBox(FRoot.Children[I]).Y;
  ScalePageLines(FPageLines,Factor);
  Height:=Round(Height*Factor); FBaseHeight:=Round(FBaseHeight*Factor);
  FScale:=FScale*Factor; FPointPixels:=FPointPixels*Factor;
end;
procedure TParagraphDraft.PlacePageLines(const Shifts:TPageShifts; NewHeight:Integer);
var I,J:Integer; Box:TDraftBox;
begin
  if (Generated<>nil) and Generated.IsNative and IsGeneratedTeXBlock(FSource) then begin
    if (Height=NewHeight) and SamePageShifts(Shifts,FAppliedPageShifts) then Exit;
    Generated.PlacePageLines(Shifts,NewHeight); Height:=Generated.Height;
    if (FRoot<>nil) and (FRoot.Children.Count>0) then TDraftBox(FRoot.Children[0]).H:=Height;
    FAppliedPageShifts:=Copy(Shifts);
    UpdateSourceMap;
    Exit;
  end;
  PageLines;
  if Length(Shifts)<>Length(FPageLines) then Exit;
  if (Height=NewHeight) and SamePageShifts(Shifts,FAppliedPageShifts) then Exit;
  RestoreEditingSpace;
  Height:=NewHeight; FAppliedPageShifts:=Copy(Shifts);
  for I:=0 to High(FPageOrigins) do if FPageGroups[I]>=0 then begin
    Box:=TDraftBox(FRoot.Children[I]); J:=FPageGroups[I];
    Box.Y:=FPageOrigins[I]+Shifts[J];
    if Box is TLongTableRow then TLongTableRow(Box).PlaceRepeats(
      (J>0) and (Shifts[J]-Shifts[J-1]>2),(J<High(Shifts)) and (Shifts[J+1]-Shifts[J]>2));
  end;
  UpdateSourceMap;
end;
{$I drafteditspace.inc}
function TParagraphDraft.ContentInkBounds:TRect;
var I:Integer; Box:TDraftBox;
begin
  Result:=Rect(MaxInt,MaxInt,0,0);
  if FRoot<>nil then for I:=0 to FRoot.Children.Count-1 do begin
    Box:=TDraftBox(FRoot.Children[I]);
    Result.Left:=Min(Result.Left,Box.X); Result.Right:=Max(Result.Right,Box.X+Box.W);
    Result.Top:=Min(Result.Top,Box.Y+InkTop(Box)); Result.Bottom:=Max(Result.Bottom,Box.Y+InkBottom(Box));
  end;
  if (Result.Right<=Result.Left) or (Result.Bottom<=Result.Top) then Result:=Rect(10,10,10,10);
end;
function TParagraphDraft.MarginBounds:TRect;
var I:Integer; Box:TDraftBox;
begin
  Result:=Rect(0,0,0,0); if FRoot=nil then Exit;
  for I:=FFirstMargin to FRoot.Children.Count-1 do begin
    Box:=TDraftBox(FRoot.Children[I]); if Box.MarginAnchor=nil then Continue;
    if Result.IsEmpty then Result:=Rect(Box.X,Box.Y,Box.X+Box.W,Box.Y+Box.H)
    else Result:=Rect(Min(Result.Left,Box.X),Min(Result.Top,Box.Y),Max(Result.Right,Box.X+Box.W),Max(Result.Bottom,Box.Y+Box.H));
  end;
end;
function TParagraphDraft.LabelBox(Node:TMathNode; Size:Integer):TDraftBox;
var Field:TMathNode; Part:TDraftBox; Font:string; Style:TFontStyles; Color:TColor; Pixel:Integer; MathLeaf:Boolean;
  procedure Add(const Text:string; ID:Integer);
  begin
    Part:=Leaf(Text,ID,Size,0); Part.X:=Result.W; Inc(Result.W,Part.W);
    Result.H:=Max(Result.H,Part.H); Result.Baseline:=Max(Result.Baseline,Part.Baseline); Result.Children.Add(Part);
  end;
begin
  Result:=TDraftBox.Create;
  if Node.Children.Count=0 then Exit;
  Field:=TMathNode(Node.Children[0]); if Field.Children.Count=0 then Exit; Field:=TMathNode(Field.Children[0]);
  Font:=FDefaultFont; Style:=FDefaultStyle; Pixel:=FDefaultHeight; Color:=FDefaultColor; MathLeaf:=FMathLeaf;
  FDefaultFont:='Monospace'; FDefaultStyle:=[]; FDefaultHeight:=0; FDefaultColor:=clGray; FMathLeaf:=True;
  try Add('[',-1); Add(Field.Text,Field.ID); Add(']',-1);
  finally FDefaultFont:=Font; FDefaultStyle:=Style; FDefaultHeight:=Pixel; FDefaultColor:=Color; FMathLeaf:=MathLeaf; end;
end;
function TParagraphDraft.GeneratedBox(Node:TMathNode; Width:Integer):TDraftBox;
var Link:TGeneratedLink; Box:TDraftBox; Preview:TGeneratedPreview; Owned:Boolean;
begin
  Result:=nil; Preview:=Generated; Owned:=False;
  if Preview=nil then begin
    Preview:=TGeneratedPreview.Create;
    try
      if not Preview.EnsureNative(FCanvas,Node.TeX,Directory,Context,Width,FMathBaseSize,FScale,MeasureEm(FMathBaseSize),Macros,TeXEngine) then Exit;
      Owned:=True;
    finally if not Owned then Preview.Free; end;
  end;
  if Preview.Width<1 then begin if Owned then Preview.Free; Exit; end;
  Result:=TDraftBox.Create; Result.ID:=Node.ID; Result.Shape:=16; Result.Art.Generated:=Preview; Result.Art.OwnGenerated:=Owned;
  if Preview.IsNative then begin Result.W:=Preview.Width; Result.H:=Preview.NativeHeight; end
  else begin Result.W:=Min(Width,Round(Preview.Width*FScale)); Result.H:=Round(Preview.Height*Result.W/Preview.Width); end;
  Result.CharCount:=UTF8Length(Node.Text); SetLength(Result.Stops,Result.CharCount+1);
  if Preview.IsNative then Exit;
  for Link in Preview.Links do begin
    Box:=TDraftBox.Create; Box.LinkOffset:=Link.Offset;
    Box.X:=Round(Link.Bounds.Left*Result.W); Box.Y:=Round(Link.Bounds.Top*Result.H);
    Box.W:=Round((Link.Bounds.Right-Link.Bounds.Left)*Result.W); Box.H:=Round((Link.Bounds.Bottom-Link.Bounds.Top)*Result.H);
    Result.Children.Add(Box);
  end;
end;
function TParagraphDraft.TitleBox(Node:TMathNode; Size,Width:Integer):TDraftBox;
const Names:array[0..2] of string=('title','author','date');
var Items:TObjectList; I,K:Integer; Value,Text:string; Tree:TMathNode; D:TParagraphDraft;
    Style:TTeXTextStyle; Row,Child:TDraftBox; Cols:Boolean;
    Em,Ex,Base,Depth,Top,Skip,Last,Step:Double;
  function TitleText(const Source:string; Authors:Boolean):string;
  var P,A,First:Integer; Command,Replacement:string;
  begin
    P:=1; First:=1; Result:='';
    while NextTeXCommand(Source,P,Command,@A) do begin
      if (Macros<>nil) and not UsesStandardDefinition(Macros.Find(Command)) then Continue;
      if (Command='and') and Authors then Replacement:='\qquad '
      else if Command='today' then Replacement:=FormatDateTime('mmmm d, yyyy',Date)
      else Continue;
      Result:=Result+Copy(Source,First,A-First)+Replacement; First:=P;
    end;
    if First=1 then Exit(Source);
    Result:=Result+Copy(Source,First,MaxInt);
  end;
begin
  Result:=TDraftBox.Create; Result.ID:=Node.ID; Result.W:=Width;
  Result.CharCount:=UTF8Length(Node.Text);
  { Expanded source uses a child draft too. Only a title inside its own
    metadata would recurse. }
  if FInTitle then Exit;
  Items:=TObjectList.Create(True); D:=TParagraphDraft.Create;
  try
    InheritDraft(D); D.FInTitle:=True; D.HideEditingMarks:=True; D.ShowSourceControls:=False;
    Cols:=DocumentMeasurements(HeadingContext,TeXEngine).TwoColumns;
    TextFontUnits(FTextStyle,Directory,Em,Ex);
    TextListSpacing(FTextStyle,0,Directory,Top,Skip);
    Top:=Top+TextListPartSkip(FTextStyle,0,Directory);
    Base:=2*Em; if not Cols then Base:=Base+DocumentFontSize;
    Depth:=0;
    for I:=0 to High(Names) do begin
      PreambleCommands(HeadingContext,Names[I],Items); Value:='';
      if Items.Count>0 then Value:=TPreambleCommand(Items.Last).Argument
      else if I=2 then Value:='\today';
      if I=0 then Text:='\LARGE' else Text:='\large';
      Style:=FTextStyle; ApplyTextStyle(Style,Text,Directory); Step:=TextBaselineSkip(Style);
      if I<2 then begin
        if I=1 then Base:=Base+1.5*Em;
        Base:=Base+Step; Depth:=0;
      end;
      if Value='' then Continue;
      Text:='\centering '+Text+' '+TitleText(Value,I=1);
      Tree:=ParseParagraph(Text,Macros);
      try D.Layout(FCanvas,Tree,Width+20,True,Size,nil,Text,FScale,MeasureEm(Size));
      finally Tree.Free; end;
      Row:=D.DetachContent(Width); Result.Children.Add(Row); ClearBoxIDs(Row);
      if I=2 then Base:=Base+Em+TextBaselineDistance(FTextStyle,Depth,(Row.Baseline-InkTop(Row))/FPointPixels);
      Row.Y:=Round(Base*FPointPixels)-Row.Baseline;
      Last:=Row.Baseline;
      for K:=0 to Row.Children.Count-1 do begin
        Child:=TDraftBox(Row.Children[K]);
        if HasLineBaseline(Child) then Last:=Max(Last,Child.Y+Child.Baseline);
      end;
      Base:=Base+(Last-Row.Baseline)/FPointPixels;
      Depth:=Max(0,(InkBottom(Row)-Last)/FPointPixels);
      { The author block is a tabular with a standard row strut. }
      if I=1 then Depth:=Max(Depth,0.3*Step);
    end;
    Result.H:=Round((Base+Depth+Top+1.5*Em)*FPointPixels);
    Result.HasInkMetric:=True; Result.InkBelow:=Round(Depth*FPointPixels);
    Result.Baseline:=Result.H-Result.InkBelow; Result.InkAbove:=Result.Baseline;
  finally D.Free; Items.Free; end;
end;
function TParagraphDraft.VerticalSpaceBox(Node:TMathNode; Size,Pixels:Integer; const Dimension:TSpaceDimension):TDraftBox;
var LabelText:string; Format:TFormatSettings; Caption:TDraftBox;
begin
  Format:=DefaultFormatSettings; Format.DecimalSeparator:='.';
  LabelText:=FloatToStr(Dimension.Value,Format)+' '+Dimension.Units;
  Result:=TDraftBox.Create; Result.ID:=Node.ID; Result.Shape:=17; Result.Color:=clGray;
  Result.CharCount:=UTF8Length(Node.Text);
  Caption:=Leaf(LabelText,-1,Max(7,Round(Size*0.8)),0); Caption.Color:=clGray; Caption.X:=20;
  Result.H:=Max(Caption.H+4,Abs(Pixels)); Caption.Y:=(Result.H-Caption.H) div 2;
  Result.Children.Add(Caption); Result.W:=Caption.W+24; Result.Baseline:=Caption.Y+Caption.Baseline;
end;
procedure TParagraphDraft.ClearBoxIDs(Box:TDraftBox);
var I:Integer;
begin
  Box.ID:=-1; Box.DefinitionArgument:=-1;
  for I:=0 to Box.Children.Count-1 do ClearBoxIDs(TDraftBox(Box.Children[I]));
end;
procedure TParagraphDraft.AddSourceControl(Box:TDraftBox; PreviewBottom,Offset:Integer; Expanded,Formula:Boolean);
var Header,Part:TDraftBox; I,Gap:Integer;
begin
  Header:=TDraftBox.Create; Header.Shape:=20; Header.ToggleOffset:=Offset+FControlSourceBase; Header.ToggleFormula:=Formula;
  Header.Art.AccentVariant:=Ord(Expanded);
  Box.W:=Max(58,Box.W);
  Header.W:=Box.W-8; Header.H:=28;
  if PageDisplayScale>0 then Header.H:=Max(1,Round(Header.H/PageDisplayScale));
  Header.Baseline:=Header.H div 2;
  Header.X:=4; Header.Y:=PreviewBottom+2; Gap:=Header.H+4;
  for I:=0 to Box.Children.Count-1 do begin
    Part:=TDraftBox(Box.Children[I]); if Part.Y>=Header.Y then Inc(Part.Y,Gap);
  end;
  if Box.Baseline>=Header.Y then Inc(Box.Baseline,Gap);
  if not OverlaySourceControls or Expanded then Box.H:=Max(Box.H+Gap,Header.Y+Header.H+4);
  Box.W:=Max(Box.W,Header.W+8);
  { Source controls share a frame and theme for native diagrams and formulas.
    Header.Art.Anchor records the preview frame relative to the header. }
  Header.Art.Anchor:=Rect(-Header.X,-Header.Y,Box.W-Header.X,1);
  Box.Shape:=24; Box.Children.Add(Header);
end;
function TParagraphDraft.SourceControlVisible(const Toggle:TDraftSourceToggle):Boolean;
begin
  Result:=Toggle.Expanded or (PinnedSourceOffset=Toggle.Offset+1) or
    ((PinnedSourceOffset=0) and (PtInRect(Toggle.PreviewBounds,SourceHover) or PtInRect(Toggle.Bounds,SourceHover)));
end;
function TParagraphDraft.SourcePreviewAt(const Position:TPoint):TMathNode;
var I,Distance,Best:Integer; Node:TMathNode;
begin
  BuildSourceMap;
  Result:=nil;
  for I:=High(FRegions) downto 0 do if PtInRect(FRegions[I].Bounds,Position) then begin
    Node:=FieldByID(FRegions[I].ID);
    while Node<>nil do begin
      if (Node.Kind=mkDiagram) or ((Node.Kind=mkUnknownCommand) and IsDiagramSource(Node.TeX)) then begin Result:=nil; Break; end;
      if (Node.Kind=mkFormula) or ((Result=nil) and IsSourcePreviewNode(Node)) then Result:=Node;
      if Node.HasDefinitionFields and (Result<>nil) and
        (MathSourceOffset(Result)<MathSourceOffset(TMathNode(Node.Children[1]))) then Result:=Node;
      Node:=Node.Parent;
    end;
    if Result<>nil then Exit;
  end;
  { Text owns its inline command control. The left gutter exposes the
    enclosing environment, including lists without a printed heading. }
  Best:=33;
  for I:=0 to High(FRegions) do if (Position.Y>=FRegions[I].Bounds.Top) and
    (Position.Y<FRegions[I].Bounds.Bottom) then begin
    Distance:=FRegions[I].Bounds.Left-Position.X;
    if (Distance<0) or (Distance>=Best) then Continue;
    Node:=FieldByID(FRegions[I].ID);
    while (Node<>nil) and (Node.Kind<>mkEnvironment) do Node:=Node.Parent;
    if (Node<>nil) and IsSourcePreviewNode(Node) then begin Result:=Node; Best:=Distance; end;
  end;
end;
function TParagraphDraft.SourcePreviewBox(Node:TMathNode; Preview,Code:TDraftBox; Inline:Boolean; Padding:Integer):TDraftBox;
var Width:Integer; Background:TDraftBox;
begin
  ClearBoxIDs(Preview); Result:=Code;
  Width:=Max(Code.W,Preview.W)+2*Padding;
  Preview.X:=(Width-Preview.W) div 2; Preview.Y:=Padding;
  Code.OffsetChildren(0,Preview.H+Padding+2);
  Background:=TDraftBox.Create; Background.CodeBackground:=True; Background.X:=1;
  Background.Y:=Preview.H+Padding+2; Background.H:=Code.H+4;
  Code.Children.Insert(0,Background); Code.Children.Add(Preview);
  Code.W:=Width; Inc(Code.H,Preview.H+2*Padding+4); Code.Baseline:=Preview.Baseline+Padding;
  Code.CodeBackground:=False; Code.ID:=Node.ID; Code.InlineFlow:=Inline;
  if ShowSourceControls then AddSourceControl(Code,Preview.Y+Preview.H,
    Node.SourceStart,True,True);
  Background.W:=Code.W-2; Preview.X:=(Code.W-Preview.W) div 2;
end;
function TParagraphDraft.ProseSourceBox(Node:TMathNode; Size,Width:Integer):TDraftBox;
var Draft:TParagraphDraft; Preview,Code:TDraftBox;
begin
  Draft:=TParagraphDraft.Create; Preview:=nil; Code:=nil;
  try
    InheritDraft(Draft); Draft.HideEditingMarks:=True; Draft.HideEnvironmentCaptions:=True;
    Draft.ShowSourceControls:=False;
    Draft.ContextOffset:=ContextOffset+MathSourceOffset(Node);
    Draft.Layout(FCanvas,Node.SourcePreview,Width+20,True,FMathBaseSize,nil,
      Node.SourcePreview.TeX,FScale,MeasureEm(FMathBaseSize));
    Preview:=Draft.DetachContent(-1);
    Code:=DefinitionBox(TMathNode(Node.Children[0]),Size,Width);
    Result:=SourcePreviewBox(Node,Preview,Code,True); Preview:=nil; Code:=nil;
  finally Code.Free; Preview.Free; Draft.Free; end;
end;
function TParagraphDraft.DefinitionBox(Node:TMathNode; Size,Width:Integer):TDraftBox;
var Field,BodyTree:TMathNode; OldFont,S,DiagramContext:string;
    P,Count,OldHeight,I,J,BodyX,BodyY:Integer;
    Part,NameBox,BodyBox,ArgumentBox,Diagram,CodeBackground:TDraftBox;
    BodyDraft:TParagraphDraft; OldStyle:TFontStyles; OldMathLeaf,OldCodeLeaf:Boolean;
    Definition:TCommandDefinition; OwnTree,Pending,Expanded:Boolean; Content:TRect; Region:TDraftRegion;
    PDF:IVectorDocument; PW,PH,Border:Double; Info:TMacroInfo;
  procedure MeasureSource;
  var A,First,Chars,MaxChars,CommentStart,Bytes,LowChar,HighChar,Middle,RunWidth:Integer;
      Line:string; FixedPitch:Boolean; OldColor:TColor;
  begin
    Result.CodeBackground:=True;
    OldFont:=FDefaultFont; OldStyle:=FDefaultStyle; OldHeight:=FDefaultHeight; OldColor:=FDefaultColor; OldMathLeaf:=FMathLeaf;
    OldCodeLeaf:=FCodeLeaf; FCodeLeaf:=True;
    FDefaultFont:=SourceFontName; if FDefaultFont='' then FDefaultFont:='Monospace';
    FDefaultStyle:=[]; FDefaultHeight:=Round(SourceFontPixels*FScale); FDefaultColor:=clGray; FMathLeaf:=True;
    if Node.Kind=mkComment then begin Result.Color:=$408040; FDefaultColor:=Result.Color; end
    else Result.Color:=clGray;
    try
      { Measure a run: a rounded single-glyph advance overestimates the number
        of characters that fit, especially with fractional Qt font metrics. }
      Part:=Leaf(StringOfChar('M',64),-1,Size,0); RunWidth:=Max(1,Part.W); Part.Free;
      MaxChars:=Max(1,Floor((Width-8)*64/RunWidth));
      FixedPitch:=TeXTextWidth(FCanvas,StringOfChar('i',64))=RunWidth;
      P:=1; First:=0; Result.H:=4; CommentStart:=SourceCommentStart(S,P);
      repeat
        A:=P; Chars:=0;
        while (P<=Length(S)) and not (S[P] in [#10,#13]) and (Chars<MaxChars) do begin
          Bytes:=UTF8CodepointSize(PChar(S)+P-1); Inc(P,Max(1,Bytes)); Inc(Chars);
        end;
        Line:=Copy(S,A,P-A); Part:=Leaf(Line,Field.ID,Size,First);
        if (Part.W>Width-8) and (Chars>1) then begin
          LowChar:=1; HighChar:=Chars;
          while HighChar-LowChar>1 do begin
            Middle:=(HighChar+LowChar) div 2;
            if TeXTextWidth(FCanvas,UTF8Copy(Line,1,Middle))<=Width-8 then LowChar:=Middle
            else HighChar:=Middle;
          end;
          Chars:=LowChar; Line:=UTF8Copy(Line,1,Chars); P:=A+Length(Line);
          Part.Free; Part:=Leaf(Line,Field.ID,Size,First);
        end;
        Part.TextMonospaced:=FixedPitch and (Length(Line)=Chars) and (Pos(#9,Line)=0) and
          (Abs(Part.W-Chars*Double(RunWidth)/64)<=1);
        Count:=Chars;
        if (P<=Length(S)) and (S[P] in [#10,#13]) then begin
          if (S[P]=#13) and (Copy(S,P+1,1)=#10) then begin Inc(P); Inc(Count); end;
          Inc(P); Inc(Count);
        end;
        Part.CharCount:=Count; Part.Anchored:=False;
        Part.CodeText:=True;
        Part.CodeComment:=(CommentStart>0) and (A>CommentStart);
        if Count>Chars then CommentStart:=SourceCommentStart(S,P);
        { At fractional zoom the display font can round to another point size.
          Scale the same caret positions as the source line. }
        if (not DeferSourceMap or (PageDisplayScale>0)) and not (PageLayout and MeasureOnly) then
          CodeStops(Part,Part.Stops);
        Part.X:=4; Part.Y:=Result.H;
        if Result.Children.Count=0 then Result.Baseline:=Part.Y+Part.Baseline;
        Inc(Result.H,Part.H+2); Result.W:=Max(Result.W,Part.W+8); Result.Children.Add(Part);
        Inc(First,Count);
      until P>Length(S);
      Inc(Result.H,2);
    finally FDefaultFont:=OldFont; FDefaultStyle:=OldStyle; FDefaultHeight:=OldHeight; FDefaultColor:=OldColor; FMathLeaf:=OldMathLeaf; FCodeLeaf:=OldCodeLeaf; end;
  end;
  procedure ArgumentPart(const Text:string; ID:Integer; Editable:Boolean=False);
  var Piece:TDraftBox;
  begin
    Piece:=Leaf(Text,ID,Size,0); Piece.X:=ArgumentBox.W; Inc(ArgumentBox.W,Piece.W);
    if Editable then begin Piece.Shape:=12; Piece.Color:=clGray; end;
    ArgumentBox.Baseline:=Max(ArgumentBox.Baseline,Piece.Baseline);
    ArgumentBox.H:=Max(ArgumentBox.H,Piece.H); ArgumentBox.Children.Add(Piece);
  end;
begin
  if HideEditingMarks and (Node.Kind=mkUnknownCommand) and (Macros<>nil) then begin
    S:=Node.TeX; P:=1; Info:=Macros.Find(ReadTeXCommand(S,P));
    if (Info<>nil) and ((Info.PreviewAdapter='metadata') or (Info.PreviewAdapter='directive')) then Exit(TDraftBox.Create);
  end;
  Result:=TDraftBox.Create; Result.Shape:=12; Result.ID:=Node.ID; Result.InlineFlow:=True; Result.BreakAfter:=True;
  if Node.HasDefinitionFields then begin
    Result.Color:=$258ADF;
    OldFont:=FDefaultFont; OldStyle:=FDefaultStyle; OldHeight:=FDefaultHeight; OldMathLeaf:=FMathLeaf; OldCodeLeaf:=FCodeLeaf;
    FDefaultFont:=SourceFontName; if FDefaultFont='' then FDefaultFont:='Monospace';
    FDefaultStyle:=[]; FDefaultHeight:=Round(SourceFontPixels*FScale); FMathLeaf:=True; FCodeLeaf:=True;
    try
      Field:=TMathNode(Node.Children[0]); NameBox:=Leaf(Field.Text,Field.ID,Size,0);
      Part:=Leaf('\',-1,Size,0);
    finally FDefaultFont:=OldFont; FDefaultStyle:=OldStyle; FDefaultHeight:=OldHeight; FMathLeaf:=OldMathLeaf; FCodeLeaf:=OldCodeLeaf; end;
    NameBox.Shape:=12; NameBox.Color:=clGray;
    Part.X:=4; Part.Y:=4; Result.Children.Add(Part);
    NameBox.X:=Part.X+Part.W; NameBox.Y:=4; Result.Children.Add(NameBox);
    { Argument braces are editor notation, not OT1 text slots. }
    FDefaultFont:=NameBox.FontName; FDefaultHeight:=NameBox.PixelHeight; FDefaultStyle:=[];
    FMathLeaf:=True; FCodeLeaf:=True;
    try
      ReadCommandDefinition(Node.TeX,Definition); P:=NameBox.X+NameBox.W+4;
      Count:=Max(Length(Definition.Arguments),DefinitionParameterCount(Definition.Body));
      for I:=1 to Count do begin
        ArgumentBox:=TDraftBox.Create; ArgumentBox.DefinitionArgument:=I-1;
        ArgumentBox.DefinitionOffset:=Node.SourceStart;
        if (I<=Length(Definition.Arguments)) and (Definition.Arguments[I-1].Kind in OptionalParameters-['e']) then begin
          ArgumentPart(Definition.Arguments[I-1].Opening+'#'+IntToStr(I)+'=',-1);
          Field:=TMathNode(Node.Children[0]);
          for J:=0 to Field.Children.Count-1 do if TMathNode(Field.Children[J]).DefinitionArgument=I-1 then begin
            Field:=TMathNode(Field.Children[J]); ArgumentPart(Field.Text,Field.ID,True); Break;
          end;
          ArgumentPart(Definition.Arguments[I-1].Closing,-1);
        end else if (I<=Length(Definition.Arguments)) and
          ((Definition.Arguments[I-1].Opening<>'') or (Definition.Arguments[I-1].Closing<>'')) and
          not (Definition.Arguments[I-1].Kind in FlagParameters) then
          ArgumentPart(Definition.Arguments[I-1].Opening+'#'+IntToStr(I)+Definition.Arguments[I-1].Closing,-1)
        else begin
          ArgumentPart('{#'+IntToStr(I)+'}',-1);
          if I>Length(Definition.Arguments) then TDraftBox(ArgumentBox.Children[0]).Color:=clGray;
        end;
        for J:=0 to ArgumentBox.Children.Count-1 do begin
          Part:=TDraftBox(ArgumentBox.Children[J]); Part.Y:=ArgumentBox.Baseline-Part.Baseline;
          ArgumentBox.H:=Max(ArgumentBox.H,Part.Y+Part.H);
        end;
        ArgumentBox.X:=P; ArgumentBox.Y:=4; Inc(P,ArgumentBox.W); Result.Children.Add(ArgumentBox);
      end;
      Part:=Leaf(':=',-1,Size,0);
    finally FDefaultFont:=OldFont; FDefaultHeight:=OldHeight; FDefaultStyle:=OldStyle; FMathLeaf:=OldMathLeaf; FCodeLeaf:=OldCodeLeaf; end;
    Part.X:=P; Part.Y:=4; Result.Children.Add(Part);
    BodyX:=Part.X+Part.W+4; BodyY:=4;
    if Width-BodyX<60 then begin BodyX:=4; BodyY:=Max(NameBox.H,Part.H)+8; end;
    Field:=TMathNode(Node.Children[1]); BodyBox:=nil;
    if (Definition.Body<>'') or (Field.Children.Count>0) then begin
      OwnTree:=Field.Children.Count=0;
      if OwnTree then BodyTree:=ParseParagraph(DefinitionPreviewSource(Field.Text,Macros),Macros)
      else BodyTree:=TMathNode(Field.Children[0]);
      BodyDraft:=TParagraphDraft.Create;
      try
        InheritDraft(BodyDraft);
        BodyDraft.MeasureOnly:=False; { The inner ink bounds size the definition box. }
        BodyDraft.SourceBase:=MathSourceOffset(BodyTree);
        BodyDraft.Layout(FCanvas,BodyTree,Max(60,Width-BodyX-4)+20,True,Size,nil,Definition.Body,FScale,MeasureEm(Size));
        BodyBox:=BodyDraft.DetachRootBox; Content:=Rect(10,10,10,10);
        for I:=0 to BodyBox.Children.Count-1 do begin
          NameBox:=TDraftBox(BodyBox.Children[I]);
          Content:=Rect(Min(Content.Left,NameBox.X),Min(Content.Top,NameBox.Y),
            Max(Content.Right,NameBox.X+NameBox.W),Max(Content.Bottom,NameBox.Y+NameBox.H));
          if I=0 then BodyBox.Baseline:=NameBox.Y+NameBox.Baseline;
        end;
        { Include actual glyph ink, not just advance widths. Italics, accents,
          and nested scripts can extend outside a child's logical box. }
        for Region in BodyDraft.Regions do Content:=Rect(Min(Content.Left,Region.Bounds.Left),
          Min(Content.Top,Region.Bounds.Top),Max(Content.Right,Region.Bounds.Right),Max(Content.Bottom,Region.Bounds.Bottom));
        BodyBox.OffsetChildren(4-Content.Left,4-Content.Top);
        Inc(BodyBox.Baseline,4-Content.Top);
        BodyBox.W:=Content.Width+8; BodyBox.H:=Content.Height+8;
      finally BodyDraft.Free; if OwnTree then BodyTree.Free; end;
      NameBox:=TDraftBox(Result.Children[1]);
    end;
    if BodyBox=nil then BodyBox:=Leaf(Field.Text,Field.ID,Size,0);
    if Field.Children.Count=0 then begin
      ClearBoxIDs(BodyBox); BodyBox.ID:=Field.ID; BodyBox.CharCount:=UTF8Length(Field.Text);
      SetLength(BodyBox.Stops,BodyBox.CharCount+1);
      for I:=0 to BodyBox.CharCount do BodyBox.Stops[I]:=Round(BodyBox.W*I/Max(1,BodyBox.CharCount));
    end;
    if ShowSourceControls then AddSourceControl(BodyBox,IfThen(Node.SourceExpanded,-2,BodyBox.H-2),
      Node.SourceStart,Node.SourceExpanded,False);
    if BodyBox.W+BodyX+4>Width then begin BodyX:=4; BodyY:=Max(NameBox.H,Part.H)+8; end;
    BodyBox.X:=BodyX; BodyBox.Y:=BodyY; Result.Children.Add(BodyBox);
    Result.W:=Max(Part.X+Part.W+4,BodyBox.X+Max(12,BodyBox.W)+4);
    Result.Baseline:=4+Max(NameBox.Baseline,BodyBox.Baseline);
    for I:=0 to Result.Children.Count-1 do begin Part:=TDraftBox(Result.Children[I]); if (Part<>BodyBox) or (BodyY=4) then Part.Y:=Result.Baseline-Part.Baseline; Result.H:=Max(Result.H,Part.Y+Part.H+4); end;
    Exit;
  end;

  if Node.Children.Count=0 then Field:=Node else Field:=TMathNode(Node.Children[0]);
  S:=Field.Text;
  Result.Color:=clGray;
  if (Node.Kind=mkUnknownCommand) and not Node.SourceEditing and IsDiagramSource(S) and DiagramPreviewEnabled(S) then begin
    Result.DiagramContent:=True;
    Diagram:=TDraftBox.Create;
    try
      Diagram.Art.Image:=TDraftImage.Create(False);
      DiagramContext:=HeadingContext+LineEnding+TeXContextDeclarations(Copy(FSource,1,MathSourceOffset(Node)),True);
      if RequestDiagramPreview(DiagramContext,S,Directory,TeXEngine,
        DiagramSitePrefix+':'+IntToStr(ContextOffset+MathSourceOffset(Node)),PDF,Diagram.Picture,Pending) then begin
        Diagram.Shape:=10; Diagram.Surface.SetSourceGraphics(S);
        PW:=Diagram.Picture.Width*72/120; PH:=Diagram.Picture.Height*72/120;
        if PDF<>nil then begin PDF.PageSize(1,PW,PH); Diagram.Surface.SetVector(PDF,1); end;
        if ShowSourceControls and not Node.SourceCollapsed then Node.SourceExpanded:=True;
        Expanded:=ShowDiagramSource or Node.SourceExpanded;
        { Both renderers reserve transparent space for strokes. Exclude it
          from page geometry. LaTeX picture already has explicit bounds. }
        Border:=0;
        if PageLayout and not Expanded and (DiagramPackage(S)<>'') then Border:=PreviewBorderPoints;
        if PageLayout and not Expanded then
          Diagram.W:=Max(1,Round(PW*Min(120*FScale/72,Width/Max(1.0,PW-2*Border))))
        else Diagram.W:=Max(1,Min(Width-8,Round(PW*120*FScale/72)));
        Diagram.H:=Max(1,Round(PH*Diagram.W/Max(1,PW)));
        Diagram.Y:=4; Diagram.Baseline:=Diagram.H;
        if Expanded then begin
          MeasureSource;
          Result.OffsetChildren(0,Diagram.H+6);
          CodeBackground:=TDraftBox.Create; CodeBackground.CodeBackground:=True;
          CodeBackground.X:=1; CodeBackground.Y:=Diagram.H+6; CodeBackground.H:=Result.H-1;
          Result.Children.Insert(0,CodeBackground);
          Inc(Result.H,Diagram.H+6); Inc(Result.Baseline,Diagram.H+6);
        end else begin
          if PageLayout then begin
            Diagram.Y:=-Round(Border*Diagram.W/Max(1.0,PW));
            Result.H:=Max(1,Diagram.H+2*Diagram.Y); Result.Baseline:=Result.H;
            Result.HasInkMetric:=True; Result.InkAbove:=Result.H;
          end else begin Result.H:=Diagram.H+8; Result.Baseline:=Diagram.H+4; end;
        end;
        Result.W:=Max(1,Max(Result.W,Diagram.W+2*Diagram.Y));
        Result.CodeBackground:=False;
        if ShowSourceControls then AddSourceControl(Result,Diagram.Y+Diagram.H,Node.SourceStart,Expanded,False);
        if Expanded then CodeBackground.W:=Result.W-2;
        Diagram.X:=(Result.W-Diagram.W) div 2;
        if ShowSourceControls then Result.Children.Insert(Result.Children.Count-1,Diagram)
        else Result.Children.Add(Diagram);
        Diagram:=nil;
        if Pending then Result.Color:=$16A9CF;
        Exit;
      end;
    finally Diagram.Free; end;
  end;
  MeasureSource;
end;
{$I commutativelayout.inc}
procedure TParagraphDraft.UseTextFamily;
begin
  FDefaultHeight:=0;
  if FTextStyle.Family=FTextStyle.Sans then FDefaultFont:='Latin Modern Sans'
  else if FTextStyle.Family=FTextStyle.Mono then FDefaultFont:='Latin Modern Mono'
  else FDefaultFont:='Latin Modern Roman';
end;
procedure TParagraphDraft.TextAttributes(out Family,Series,Shape:string);
begin
  Family:=FTextStyle.Family; Series:=FTextStyle.Series; Shape:=FTextStyle.Shape;
  if FDefaultFont='Latin Modern Sans' then Family:=FTextStyle.Sans
  else if FDefaultFont='Latin Modern Mono' then Family:=FTextStyle.Mono;
  if (fsBold in FDefaultStyle) and (Series='m') then Series:='bx';
  if (fsItalic in FDefaultStyle) and (Shape='n') then Shape:='it';
end;
function TParagraphDraft.TextFontShape(const Family,Series,Shape:string; Points:Double; const Encoding:string; Effective:PDouble):string;
var I:Integer; Selected:Double;
begin
  for I:=0 to High(FTextShapes) do
    if (FTextShapes[I].Points=Points) and (FTextShapes[I].Family=Family) and
      (FTextShapes[I].Series=Series) and (FTextShapes[I].Shape=Shape) and
      (FTextShapes[I].Encoding=Encoding) then begin
      if Effective<>nil then Effective^:=FTextShapes[I].Effective;
      Exit(FTextShapes[I].FileName);
    end;
  Selected:=Points;
  if Encoding='TU' then Result:=UnicodeFontShape(Family,Series,Shape,Points,Directory)
  else Result:=MetricFontShape(Family,Series,Shape,Points,Directory,Encoding,@Selected);
  if Effective<>nil then Effective^:=Selected;
  I:=Length(FTextShapes); if I>=128 then Exit;
  SetLength(FTextShapes,I+1);
  FTextShapes[I].Family:=Family; FTextShapes[I].Series:=Series; FTextShapes[I].Shape:=Shape;
  FTextShapes[I].Points:=Points; FTextShapes[I].Effective:=Selected;
  FTextShapes[I].Encoding:=Encoding; FTextShapes[I].FileName:=Result;
end;
procedure TParagraphDraft.SelectBoxFont(Box:TDraftBox);
begin
  FCanvas.Font.Name:=WidgetTeXFace(Box.FontName,Box.Size);
  FCanvas.Font.Style:=Box.FontStyle;
  if Box.PixelHeight>0 then FCanvas.Font.Height:=-Box.PixelHeight else FCanvas.Font.Size:=Box.Size;
end;
function TParagraphDraft.Leaf(const S:string; ID,Size,FirstChar:Integer):TDraftBox;
var Metrics:TLCLTextMetric; Extent:TSize; Above,Depth,Em,ExactPoints,RunWidth:Double; Style,Family,FontFile,Series,Shape,Encoding,Character,Previous:string; Font:TTeXFontMetric; I,J,Code,P,Bytes:Integer; Child,SpaceBox:TDraftBox; Face:TFontFace;
    CharacterCJK,PreviousCJK,HasCJK:Boolean;
begin
  HasCJK:=ContainsCJK(S);
  Result:=TDraftBox.Create; Result.ID:=ID; Result.Text:=S;
  Result.Size:=Size; Result.FirstChar:=FirstChar;
  Result.FontName:=FDefaultFont; Result.FontStyle:=FDefaultStyle;
  Result.TextEm:=MeasureEm(Size);
  if not FMathLeaf then Result.TextEm:=FPointPixels*FTextStyle.Points;
  Result.PixelHeight:=FDefaultHeight; if Result.PixelHeight=0 then Result.PixelHeight:=Max(1,Round(Result.TextEm));
  Result.Color:=FDefaultColor;
  { Empty insertion slots share the font of adjacent formula fields. }
  if FMathLeaf and (S='') then
    for I:=0 to High(FEmptyMetrics) do with FEmptyMetrics[I] do
      if (Pixels=Result.PixelHeight) and (Style=Result.FontStyle) and (Name=Result.FontName) then begin
        Result.H:=Height; Result.Baseline:=Baseline; Exit;
      end;
  if not FMathLeaf then StyleBox(Result,AnchorFor(ID));
  if not FMathLeaf and HasCJK and (UTF8Length(S)>1) then begin
    SetLength(Result.Stops,UTF8Length(S)+1);
    P:=1; Character:=''; CharacterCJK:=False;
    for I:=1 to High(Result.Stops) do begin
      Previous:=Character; PreviousCJK:=CharacterCJK;
      Bytes:=Min(Max(1,UTF8CodepointSize(PChar(S)+P-1)),Length(S)-P+1);
      Character:=Copy(S,P,Bytes); Inc(P,Bytes); CharacterCJK:=ContainsCJK(Character);
      if (I>1) and CharacterCJK and PreviousCJK then
        Inc(Result.W,Round(FTextStyle.CJKSpacing*Result.TextEm));
      { Heading numbers and captions also need xeCJK's CJK/Latin glue.
        A combined label bypasses the paragraph's separate-token glue. }
      if (I>1) and (CharacterCJK<>PreviousCJK) and
        (Trim(Character)<>'') and (Trim(Previous)<>'') and
        (Pos(Character,',.;:!?)]}，。！？、：；）》】」』')=0) and
        (Pos(Previous,'([{（【《「『')=0) then begin
        SpaceBox:=Leaf(' ',-1,Size,0); Inc(Result.W,SpaceBox.W); SpaceBox.Free;
      end;
      Child:=Leaf(Character,-1,Size,FirstChar+I-1); Child.X:=Result.W;
      Result.Children.Add(Child); Inc(Result.W,Child.W); Result.Stops[I]:=Result.W;
      Result.Baseline:=Max(Result.Baseline,Child.Baseline);
    end;
    for I:=0 to Result.Children.Count-1 do begin
      Child:=TDraftBox(Result.Children[I]); Child.Y:=Result.Baseline-Child.Baseline; Result.H:=Max(Result.H,Child.Y+Child.H);
    end;
    Exit;
  end;
  Face:=Default(TFontFace);
  if not FCodeLeaf and (not FMathLeaf or HasCJK) then begin
    TextAttributes(Family,Series,Shape);
    if HasCJK and (FTextStyle.CJKFamily<>'') then Style:=FTextStyle.CJKFamily
    else if Family=FTextStyle.Sans then Style:='sf'
    else if Family=FTextStyle.Mono then Style:='tt'
    else if HasCJK or (Family=FTextStyle.Roman) then Style:='rm'
    else Style:=Family;
    Face:=DocumentTextFace(HeadingContext,Style,Series,Shape,Directory,HasCJK,TeXEngine);
    if Face.Name<>'' then begin
      Result.FontName:=Face.Name; Result.FontStyle:=[];
      if Face.Bold then Include(Result.FontStyle,fsBold); if Face.Italic then Include(Result.FontStyle,fsItalic);
      Result.TextEm:=Result.TextEm*Face.Scale; Result.PixelHeight:=Max(1,Round(Result.TextEm));
      if not HasCJK then begin
        Family:=ResolveTeXFont(Face.Name); if Family<>'' then Result.FontName:=Family;
      end;
    end;
  end;
  if not FCodeLeaf and HasCJK and (UTF8Length(S)=1) then begin
    FontFile:=Face.FileName;
    if FontFile='' then FontFile:=OpenTypeFontFile(Result.FontName,Result.FontStyle);
    Result.TextOutlineFont:=FontFile;
    Code:=UTF8CodepointToUnicode(PChar(S),I);
    if (FontFile<>'') and (Face.Features<>'') then begin
      Result.TextOutlineFont:=FontFile; Result.TextFeatures:=Face.Features; ShapeTextBox(Result);
    end;
    if Result.TextRun.Valid then Result.Glyph:=RunGlyph(Result,0)
    else if FontFile<>'' then begin
      if not ReadyUnicodeGlyph(FontFile,Code,J) then begin
        { This pass only discovers the faces and characters in a new card.
          It is discarded before painting or publishing any dimensions. }
        Result.W:=Result.PixelHeight; Result.H:=Result.W; Result.Baseline:=Round(0.84*Result.H);
        SetLength(Result.Stops,2); Result.Stops[1]:=Result.W; Exit;
      end;
      Result.Glyph:=J;
    end;
    if (Result.Glyph>=0) or Result.TextRun.Valid then begin
      Em:=Result.TextEm;
      if not Result.TextRun.Valid then begin
        Result.Shape:=11; Result.W:=Round(TeXGlyphMetrics[Result.Glyph].Advance*Em);
        Result.HasInkMetric:=True;
        Result.InkAbove:=Ceil(TeXGlyphMetrics[Result.Glyph].Above*Em);
        Result.InkBelow:=Ceil((TeXGlyphMetrics[Result.Glyph].Height-TeXGlyphMetrics[Result.Glyph].Above)*Em);
      end;
      Result.Baseline:=Max(Result.InkAbove,Round(0.7*1.2*Em));
      Result.H:=Result.Baseline+Max(Result.InkBelow,Round(0.3*1.2*Em));
      SetLength(Result.Stops,2); Result.Stops[1]:=Result.W;
    end;
  end;
  if not FCodeLeaf and not FMathLeaf and not HasCJK and (Face.Name='') then begin
    ExactPoints:=FTextStyle.Points;
    Encoding:=FTextStyle.Encoding; if Encoding='TU' then Encoding:='OT1';
    Result.TextFont:=TextFontShape(Family,Series,Shape,ExactPoints,Encoding,@ExactPoints);
    if FTextStyle.Encoding='TU' then ExactPoints:=FTextStyle.Points;
    Result.TextMonospaced:=Family=FTextStyle.Mono;
    if Result.TextFont='' then Result.TextFont:='cmr10';
    Font:=TeXFontMetric(Result.TextFont);
    if Font.Measured or (FTextStyle.Encoding='TU') or (Copy(Result.TextFont,1,5)='rm-lm') or (Copy(Result.TextFont,1,5)='ec-lm') or
      (Font.T1 and not HasNativeTeXFace(Result.TextFont)) then begin
      { The NFSS family, not the widget fallback font name, chooses the
        outline. Beamer and inherited font switches can select sans while
        FontName still contains the default Roman fallback. }
      Family:=LatinModernFamily(Family);
      if Font.T1 and (Pos('sc',Shape)=1) then Series:='m';
      Result.TextOutlineFont:=TextFontShape(Family,Series,Shape,ExactPoints,'TU');
    end;
    Result.TextRun:=ShapeWord(Result,S,Font);
    if not Result.TextRun.Valid and (Result.TextOutlineFont='') and (Length(S)<>UTF8Length(S)) then
      Result.TextOutlineFont:=TextFontShape(LatinModernFamily(Family),Series,Shape,ExactPoints,'TU');
    if not Result.TextRun.Valid and (Result.TextOutlineFont<>'') then begin
      if not Result.TextMonospaced then Result.TextFeatures:='tlig=1';
      Result.TextRun:=ShapeOpenType(Result.TextOutlineFont,S,Result.TextFeatures);
      if Result.TextRun.Valid then Result.TextFont:='';
    end;
    if Result.TextRun.Valid then begin
      Em:=FPointPixels*ExactPoints;
      Result.TextEm:=Em;
      if (Result.TextOutlineFont<>'') and (Result.TextFont<>'') and not Result.TextRun.T1 then begin
        { TU uses Unicode input. OT1 supplies ligatures and kerning here, but
          its punctuation slots are not the Unicode characters at those codes. }
        RunWidth:=-1;
        for I:=0 to High(Result.TextRun.Glyphs) do with Result.TextRun.Glyphs[I] do begin
          if (Count=1) and (Code in [60,62,92,94,95,123..126]) then begin
            J:=ChooseTeXGlyph('unicode-'+Result.TextOutlineFont+'-'+IntToStr(Code));
            if J>=0 then begin
              if RunWidth<0 then RunWidth:=X;
              Outline:=J+1; RetainTeXGlyph(J);
              Result.TextRun.Glyphs[I].Advance:=TeXGlyphMetrics[J].Advance; Kern:=0;
              Result.TextRun.Height:=Max(Result.TextRun.Height,TeXGlyphMetrics[J].Above);
              Result.TextRun.Depth:=Max(Result.TextRun.Depth,TeXGlyphMetrics[J].Height-TeXGlyphMetrics[J].Above);
            end;
          end;
          if RunWidth<0 then Continue;
          X:=RunWidth;
          for J:=1 to Count-1 do Result.TextRun.Stops[First+J]:=X+Result.TextRun.Glyphs[I].Advance*J/Count;
          RunWidth:=X+Result.TextRun.Glyphs[I].Advance+Kern;
          Result.TextRun.Stops[First+Count]:=RunWidth;
        end;
        if RunWidth>=0 then Result.TextRun.Width:=RunWidth;
      end;
      Result.W:=Round(Result.TextRun.Width*Em);
      Result.HasInkMetric:=True; Result.InkAbove:=Round(Result.TextRun.Height*Em); Result.InkBelow:=Round(Result.TextRun.Depth*Em);
      Result.Baseline:=Max(Round(Result.TextRun.Height*Em),Round(0.7*1.2*Em));
      Result.H:=Result.Baseline+Max(Round(Result.TextRun.Depth*Em),Round(0.3*1.2*Em));
      Result.SetTextStops;
      if S=' ' then begin
        if (FTextStyle.Encoding='TU') and not Result.TextMonospaced then begin
          Result.GlueStretch:=Result.TextRun.Width*Em/2; Result.GlueShrink:=Result.TextRun.Width*Em/3;
        end else begin
          if Length(Font.Parameters)>2 then Result.GlueStretch:=Font.Parameters[2]*Em;
          if Length(Font.Parameters)>3 then Result.GlueShrink:=Font.Parameters[3]*Em;
        end;
      end;
    end;
  end;
  if not FCodeLeaf and not FMathLeaf and not HasCJK and (Face.FileName<>'') then begin
    Result.TextOutlineFont:=Face.FileName; Result.TextFeatures:=Face.Features;
    Result.NoHyphenation:=not Face.Hyphenate;
    ShapeTextBox(Result);
    if Result.TextRun.Valid then begin
      Result.Baseline:=Max(Result.InkAbove,Round(0.7*1.2*Result.TextEm));
      Result.H:=Result.Baseline+Max(Result.InkBelow,Round(0.3*1.2*Result.TextEm));
      if S=' ' then begin
        Em:=Result.TextRun.Width*Result.TextEm;
        Result.GlueStretch:=Em/2*Face.SpaceStretch; Result.GlueShrink:=Em/3*Face.SpaceShrink;
        Result.TextRun.Width:=Result.TextRun.Width*Face.WordSpace;
        Result.W:=Round(Result.TextRun.Width*Result.TextEm); Result.Stops[1]:=Result.W;
      end;
    end;
  end;
  { TeX metrics already give all advances and baselines. Selecting and measuring
    the same run in the widget font system adds work and cannot improve them. }
  if not Result.TextRun.Valid and (Result.Shape<>11) then begin
    SelectBoxFont(Result);
    {$IFDEF LCLwin32}
    if FMathLeaf and not FCodeLeaf and (Result.FontName=MathFallbackFont) then begin
      { The font-wide Windows ascent covers the tallest extensible delimiter.
        Only the glyphs in this run contribute to the formula's height. }
      SetLength(Result.Stops,UTF8Length(S)+1);
      if MeasureMathRun(FCanvas,S,Result.MathGlyphs,Result.Stops,Result.W,Result.H,Result.Baseline) then begin
        Result.HasInkMetric:=True; Result.InkAbove:=Result.Baseline;
        Result.InkBelow:=Result.H-Result.Baseline; Exit;
      end;
      Result.Stops:=nil;
    end;
    {$ENDIF}
    Extent:=TeXTextExtent(FCanvas,S); Result.W:=Extent.cx;
    {$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
    { Qt's extent reports the font height for every nonempty run. }
    if Extent.cy=0 then Extent.cy:=FCanvas.TextHeight('Mg');
    {$ELSE}
    Extent.cy:=Max(Extent.cy,FCanvas.TextHeight('Mg'));
    {$ENDIF}
    Result.H:=Max(1,Extent.cy); Result.Baseline:=Result.H*4 div 5;
    if FCanvas.GetTextMetrics(Metrics) then
    begin Result.H:=Max(Result.H,Metrics.Height); Result.Baseline:=Metrics.Ascender; end;
    {$IFDEF LCLwin32}
    if FMathLeaf and not FCodeLeaf and (Result.FontName=MathFallbackFont) then begin
      Result.H:=Result.PixelHeight; Result.Baseline:=Round(Result.H*0.8);
    end;
    {$ENDIF}
    if FMathLeaf and (S='') and (Length(FEmptyMetrics)<12) then begin
      I:=Length(FEmptyMetrics); SetLength(FEmptyMetrics,I+1);
      with FEmptyMetrics[I] do begin
        Pixels:=Result.PixelHeight; Style:=Result.FontStyle; Name:=Result.FontName;
        Height:=Result.H; Baseline:=Result.Baseline;
      end;
    end;
    if not FCodeLeaf and not FMathLeaf and (Face.FileName<>'') then begin
      { Font ascenders describe the whole face, not the height of this TeX
        hbox. Use glyph ink for vertical packing, retaining native shaping. }
      P:=1; Above:=0; Depth:=0;
      while P<=Length(S) do begin
        Code:=NextUTF8CodePoint(S,P); J:=ChooseTeXGlyph('unicode-'+Face.FileName+'-'+IntToStr(Code));
        if J<0 then Continue;
        Above:=Max(Above,TeXGlyphMetrics[J].Above);
        Depth:=Max(Depth,TeXGlyphMetrics[J].Height-TeXGlyphMetrics[J].Above);
      end;
      Result.HasInkMetric:=True; Result.InkAbove:=Round(Above*Result.TextEm); Result.InkBelow:=Round(Depth*Result.TextEm);
    end;
  end;
  if FCodeLeaf then Exit;
  if TableCellLayout and not FMathLeaf then begin
    Style:='\mathrm'; if fsItalic in Result.FontStyle then Style:='\mathit';
    if MathInkMetrics(S,Style,Above,Depth) then begin
      Result.HasInkMetric:=True; Result.InkAbove:=Round(Above*MeasureEm(Size)); Result.InkBelow:=Round(Depth*MeasureEm(Size));
    end;
  end;
end;
function TParagraphDraft.EditingCaption(const Name:string):TDraftBox;
var FontName:string; Pixel:Integer; Style:TFontStyles; Color:TColor; MathLeaf,CodeLeaf:Boolean;
begin
  FontName:=FDefaultFont; Pixel:=FDefaultHeight; Style:=FDefaultStyle; Color:=FDefaultColor;
  MathLeaf:=FMathLeaf; CodeLeaf:=FCodeLeaf;
  try
    FDefaultFont:=SourceFontName; if FDefaultFont='' then FDefaultFont:='monospace';
    FDefaultHeight:=Max(8,Round(10*FScale)); FDefaultStyle:=[]; FDefaultColor:=clGray;
    FMathLeaf:=True; FCodeLeaf:=True; Result:=Leaf(Name,-1,8,0);
  finally
    FDefaultFont:=FontName; FDefaultHeight:=Pixel; FDefaultStyle:=Style; FDefaultColor:=Color;
    FMathLeaf:=MathLeaf; FCodeLeaf:=CodeLeaf;
  end;
end;
procedure TParagraphDraft.FormulaEnvironmentCaptions(Box:TDraftBox; Node:TMathNode);
var Names:string; Caption:TDraftBox;
  procedure Find(N:TMathNode);
  var I:Integer; Name:string;
  begin
    Name:=MathEnvironmentName(N);
    if Name<>'' then begin if Names<>'' then Names:=Names+string(' · '); Names:=Names+Name; end;
    for I:=0 to N.Children.Count-1 do Find(TMathNode(N.Children[I]));
  end;
begin
  if HideEditingMarks or HideEnvironmentCaptions then Exit; Names:=''; Find(Node); if Names='' then Exit;
  Caption:=EditingCaption(Names); Caption.X:=Max(0,(Box.W-Caption.W) div 2); Caption.Y:=Box.H+3;
  { This footer is editor chrome. Preserve the math's ink bounds and baseline. }
  Box.InkAbove:=Box.Baseline-InkTop(Box); Box.InkBelow:=Max(0,InkBottom(Box)-Box.Baseline); Box.HasInkMetric:=True;
  Box.Children.Add(Caption); Inc(Box.H,Caption.H+4);
end;
function TParagraphDraft.TextGlyph(Box:TDraftBox; Code:Integer; Literal:Boolean):Integer;
var NativeCode:Integer;
begin
  Result:=-1;
  if Code<0 then Exit(ChooseTeXGlyph('glyph-'+Box.TextOutlineFont+'-'+IntToStr(-Code-1)));
  if Box.TextOutlineFont<>'' then begin
    NativeCode:=Code;
    if Box.TextRun.T1 then NativeCode:=T1Unicode(Code)
    else if not Box.TextMonospaced and not (Literal and (Code in [60,62,92,94,95,123..126])) then NativeCode:=OT1Unicode(Code);
    Result:=ChooseTeXGlyph('unicode-'+Box.TextOutlineFont+'-'+IntToStr(NativeCode));
  end;
  if Result<0 then Result:=ChooseTeXGlyph('text-'+Box.TextFont+'-'+IntToStr(Code));
end;
function TParagraphDraft.RunGlyph(Box:TDraftBox; Index:Integer):Integer;
begin
  { Stable outline indices are shared by hit testing and painting. }
  with Box.TextRun.Glyphs[Index] do begin
    if Outline=0 then begin
      Outline:=TextGlyph(Box,Code,Count=1)+1; RetainTeXGlyph(Outline-1);
    end;
    Result:=Outline-1;
  end;
end;
function TParagraphDraft.OutlinesReady(Box:TDraftBox):Boolean;
var I:Integer;
begin
  with Box.TextRun do begin
    if not Prepared then begin
      Prepared:=True;
      for I:=0 to High(Glyphs) do
        if (Glyphs[I].Code<>32) and (RunGlyph(Box,I)<0) then begin WidgetFallback:=True; Break; end;
    end;
    Result:=not WidgetFallback;
  end;
end;
function GlyphWidthScale(Box:TDraftBox; const Glyph:TTeXTextGlyph; Index:Integer):Double; inline;
begin
  Result:=1;
  if Box.TextRun.T1 and (Box.TextOutlineFont<>'') and (Glyph.Advance>0) and (Index>=0) and
    (TeXGlyphMetrics[Index].Advance>0) then Result:=Glyph.Advance/TeXGlyphMetrics[Index].Advance;
end;
function TParagraphDraft.ShapeWord(Box:TDraftBox; const Text:string; Font:TTeXFontMetric):TTeXTextRun;
var Advances:PTextAdvances; SizeSP:Integer;
begin
  if Box.TextFont='' then Exit(ShapeOpenType(Box.TextOutlineFont,Text,Box.TextFeatures));
  if Font=nil then Font:=TeXFontMetric(Box.TextFont);
  Advances:=nil; SizeSP:=0;
  if FTextStyle.Encoding='TU' then begin
    Advances:=NativeTextAdvances(Box.TextOutlineFont);
    if (TeXEngine='lualatex') and (FPointPixels>0) then SizeSP:=Min(MaxInt,Round(65536*Box.TextEm/FPointPixels));
  end;
  Result:=Font.ShapeText(Text,Advances,SizeSP);
end;
procedure TParagraphDraft.ShapeTextBox(Box:TDraftBox);
begin
  Box.ReleaseRun;
  Box.TextRun:=ShapeWord(Box,Box.Text);
  if not Box.TextRun.Valid then Exit;
  Box.W:=Round(Box.TextRun.Width*Box.TextEm); Box.HasInkMetric:=True;
  Box.InkAbove:=Ceil(Box.TextRun.Height*Box.TextEm); Box.InkBelow:=Ceil(Box.TextRun.Depth*Box.TextEm);
  Box.SetTextStops;
end;
function TParagraphDraft.MathGlyphBox(Index,ID,Size,CharCount:Integer; OperatorGlyph:Boolean):TDraftBox;
var Em:Double;
begin
  if OperatorGlyph then Em:=ExtensionEm else Em:=MathPixels(Size);
  Result:=TDraftBox.Create; Result.Color:=FDefaultColor; Result.Shape:=8;
  Result.TextEm:=Em;
  Result.Glyph:=Index; Result.ID:=ID; Result.Size:=Size;
  Result.MeasureWidth(Max(1.0,TeXGlyphMetrics[Index].Advance*Em));
  { Keep layout distances stable; painting includes the rounded ink overhang. }
  Result.H:=Max(1,Round(TeXGlyphMetrics[Index].Height*Em));
  Result.Baseline:=Round(TeXGlyphMetrics[Index].Above*Em);
  if OperatorGlyph then Inc(Result.Baseline,Round((MathPixels(Size)-Em)*0.25));
  Result.HasInkMetric:=True; Result.InkAbove:=Result.Baseline; Result.InkBelow:=Result.H-Result.Baseline;
  Result.SetAtomicStops(CharCount);
end;
function TParagraphDraft.WidgetSymbolBox(Node:TMathNode; Size:Integer; const Symbol,Face:string):TDraftBox;
begin
  if (Symbol='') or (Face='') then Exit(nil);
  Result:=TDraftBox.Create; Result.ID:=Node.ID; Result.GlyphText:=Symbol;
  Result.FontName:=Face; Result.Color:=FDefaultColor; Result.Size:=Size;
  Result.PixelHeight:=Max(1,Round(MeasureEm(Size))); SelectBoxFont(Result);
  Result.W:=Max(1,TeXTextWidth(FCanvas,Symbol)); Result.Baseline:=Round(Result.PixelHeight*0.85);
  Result.H:=Result.Baseline+Round(Result.PixelHeight*0.25);
  Result.SetAtomicStops(UTF8Length(Node.Text));
end;
function TParagraphDraft.SymbolFont(const Font:string):string;
begin
  if Font='stmary10' then Result:=TeXOpticalFont('stmary',MathFontPoints(FMathSize.Level))
  else Result:=Font;
end;
function TParagraphDraft.PackageGlyphBox(Node:TMathNode; Size:Integer; MathMode:Boolean):TDraftBox;
var Info:TMacroInfo; I,P:Integer; Em:Double; Metric:TTeXCharMetric; Plan,Font:string;
begin
  Result:=nil; if (Macros=nil) or (Node.Kind<>mkCommand) then Exit;
  Info:=Macros.Find(Copy(Node.Text,2,MaxInt));
  { Expand wrappers such as \Square before choosing a font for their contents. }
  if (Info=nil) or ((Info.GlyphPlan='') and (Info.GlyphFont='')) then Exit;
  if Info.GlyphPlan<>'' then begin
    Plan:=Info.GlyphPlan; if MathMode and (Info.MathGlyphPlan<>'') then Plan:=Info.MathGlyphPlan;
    I:=ChooseTeXGlyph('symbol-run-'+Plan);
    if I>=0 then begin
      Result:=MathGlyphBox(I,Node.ID,Size,UTF8Length(Node.Text)); Exit;
    end;
  end;
  if Info.GlyphFont<>'' then begin
    Font:=SymbolFont(Info.GlyphFont);
    P:=Info.GlyphCode; Metric:=TeXFontMetric(Font).Chars[P];
    if FDisplayMath and (Info.SymbolClass='\mathop') and (Metric.Tag=2) then begin
      P:=Metric.Remainder; Metric:=TeXFontMetric(Font).Chars[P];
    end;
    if Info.SymbolClass='\mathop' then begin
      I:=ChooseTeXGlyph('operator-text-'+Font+'-'+IntToStr(P));
      if I>=0 then Exit(MathGlyphBox(I,Node.ID,Size,UTF8Length(Node.Text)));
    end;
    I:=ChooseTeXGlyph('text-'+Font+'-'+IntToStr(P));
    if I>=0 then begin
      Result:=TDraftBox.Create; Result.Color:=FDefaultColor; Result.ID:=Node.ID; Result.Glyph:=I; Result.Shape:=11; Result.Size:=Size;
      Em:=MeasureEm(Size);
      Result.W:=Max(1,Round(Metric.Width*Em)); Result.InkAbove:=Ceil(Metric.Height*Em); Result.InkBelow:=Ceil(Metric.Depth*Em);
      Result.HasInkMetric:=True; Result.Baseline:=Result.InkAbove; Result.H:=Max(1,Result.Baseline+Result.InkBelow);
      Result.SetAtomicStops(UTF8Length(Node.Text));
      Exit;
    end;
    if Info.GlyphFont='stmary10' then
      Exit(WidgetSymbolBox(Node,Size,TeXSymbolText('stmary/'+IntToStr(P)),ResolveTeXFont('pastex-supplement.otf')));
  end;
  { The widget font also contains the composite WASY symbols. }
  if ExtractFileName(Info.PackageSource)='wasysym.sty' then
    Result:=WidgetSymbolBox(Node,Size,TeXSymbolText('wasy/'+Info.Name),ResolveTeXFont('pastex-symbols.otf'));
end;
function TParagraphDraft.TextSymbolBox(Node:TMathNode; Size:Integer):TDraftBox;
var Family,Series,Font,Command,Visible,SymbolEncoding:string; Points,P,Code:Integer; Em:Double;
begin
  Result:=nil; P:=1; Command:=ReadTeXCommand(Node.Text,P); SymbolEncoding:=''; Code:=-1;
  case Command of
    '%','&','#','$':Visible:=Command;
    '{','textbraceleft':begin Visible:='{'; Code:=102; SymbolEncoding:='OMS'; end;
    '}','textbraceright':begin Visible:='}'; Code:=103; SymbolEncoding:='OMS'; end;
    'textbackslash':begin Visible:='\'; Code:=110; SymbolEncoding:='OMS'; end;
    'textbar':begin Visible:='|'; Code:=106; SymbolEncoding:='OMS'; end;
    'textless':begin Visible:='<'; Code:=60; SymbolEncoding:='OML'; end;
    'textgreater':begin Visible:='>'; Code:=62; SymbolEncoding:='OML'; end;
    '_','textunderscore':begin Visible:='_'; Code:=95; end;
    'textasciicircum':begin Visible:='^'; Code:=94; end;
    'textasciitilde':begin Visible:='~'; Code:=126; end;
    else Exit;
  end;
  Result:=Leaf(Visible,Node.ID,Size,0);
  if Code<0 then begin
    Result.SetAtomicStops(UTF8Length(Node.Text));
    Exit;
  end;
  Result.TextRun.Valid:=False;
  Family:=FTextStyle.Roman; if FDefaultFont='Latin Modern Sans' then Family:=FTextStyle.Sans
  else if FDefaultFont='Latin Modern Mono' then Family:=FTextStyle.Mono;
  Series:='m'; if fsBold in FDefaultStyle then Series:='bx';
  Points:=Max(5,Round(Size*MathFontPoints(0)/Max(1,FMathBaseSize)));
  Font:=Result.TextFont;
  if (SymbolEncoding<>'') and (FTextStyle.Encoding='OT1') then Font:=TextFontShape(Family,Series,'n',Points,SymbolEncoding)
  else Code:=Ord(Visible[1]);
  Result.Glyph:=ChooseTeXGlyph('text-'+Font+'-'+IntToStr(Code));
  if (FTextStyle.Encoding='TU') and (Result.TextOutlineFont<>'') then
    Result.Glyph:=ChooseTeXGlyph('unicode-'+Result.TextOutlineFont+'-'+IntToStr(Ord(Visible[1])));
  if (Visible='_') and (FTextStyle.Encoding='OT1') then begin
    Result.Shape:=14; Result.Glyph:=-1; Result.W:=Max(4,Round(Result.TextEm*0.36));
  end
  else
  if Result.Glyph>=0 then begin
    Em:=Result.TextEm; Result.Shape:=11;
    Result.W:=Round(TeXGlyphMetrics[Result.Glyph].Advance*Em);
    Result.InkAbove:=Ceil(TeXGlyphMetrics[Result.Glyph].Above*Em);
    Result.InkBelow:=Ceil((TeXGlyphMetrics[Result.Glyph].Height-TeXGlyphMetrics[Result.Glyph].Above)*Em);
    Result.HasInkMetric:=True; Result.Baseline:=Max(Result.Baseline,Result.InkAbove);
    Result.H:=Max(Result.H,Result.Baseline+Result.InkBelow);
  end;
  Result.SetAtomicStops(UTF8Length(Node.Text));
end;
function TParagraphDraft.TextAccentBox(Node:TMathNode; Size:Integer):TDraftBox;
var Base,Accent:TDraftBox; Font:TTeXFontMetric; Code,P,Top,Shift:Integer;
    Command,Encoding,FontName:string; Em,XHeight,Slant:Double;
begin
  Result:=nil;
  if (Node.Children.Count=0) or (Node.Text='') or (Node.Text[1]<>'\') then Exit;
  P:=1; Command:=ReadTeXCommand(Node.Text,P);
  Encoding:=FTextStyle.Encoding; if Encoding='TU' then Encoding:='OT1';
  Code:=TeXTextAccent(Command,Encoding);
  if Code<0 then Exit;
  Base:=TextBox(TMathNode(Node.Children[0]),Size); Em:=Base.TextEm;
  if Em<=0 then Em:=FPointPixels*FTextStyle.Points;
  FontName:=TextFontShape(FTextStyle.Family,FTextStyle.Series,FTextStyle.Shape,FTextStyle.Points,Encoding);
  Font:=TeXFontMetric(FontName);
  Accent:=TDraftBox.Create; Accent.Shape:=11; Accent.Size:=Size; Accent.TextEm:=Em; Accent.Color:=FDefaultColor;
  Accent.Glyph:=ChooseTeXGlyph('text-'+FontName+'-'+IntToStr(Code));
  if Accent.Glyph<0 then begin Accent.Free; Base.Free; Exit; end;
  Accent.W:=Round(Font.Chars[Code].Width*Em);
  Accent.Baseline:=Ceil(TeXGlyphMetrics[Accent.Glyph].Above*Em);
  Accent.H:=Ceil(TeXGlyphMetrics[Accent.Glyph].Height*Em);
  XHeight:=0.430556; Slant:=0;
  if Length(Font.Parameters)>4 then XHeight:=Font.Parameters[4];
  if Length(Font.Parameters)>0 then Slant:=Font.Parameters[0];
  { tex.web make_accent: delta=(w-a)/2+h*t-x*s, shift=x-h. }
  Shift:=Base.InkAbove-Round(XHeight*Em);
  if Command='c' then Shift:=-Round(0.2*Em)-Base.InkBelow;
  if (Command='d') or (Command='b') then Shift:=-Base.InkBelow-Round(0.65*Em);
  Accent.X:=Round((Base.W-Accent.W)/2+(Base.InkAbove-XHeight*Em)*Slant);
  Accent.Y:=Base.Baseline-Accent.Baseline-Shift;
  Top:=Min(0,Accent.Y); Base.Y:=-Top; Dec(Accent.Y,Top);
  Result:=TDraftBox.Create; Result.ID:=Node.ID; Result.Size:=Size;
  Result.W:=Max(Base.W,Accent.X+Accent.W); Result.Baseline:=Base.Baseline+Base.Y;
  Result.H:=Max(Base.Y+Base.H,Accent.Y+Accent.H);
  Result.HasInkMetric:=True; Result.InkAbove:=Result.Baseline; Result.InkBelow:=Max(Base.InkBelow,Result.H-Result.Baseline);
  Result.Children.Add(Base); Result.Children.Add(Accent);
end;
{$I documentdraft.inc}
{$I listinglayout.inc}
threadvar NativeBoxDepth:Integer;
{$I packageenvironments.inc}
{$I beamerlayout.inc}
function TParagraphDraft.FieldByID(ID:Integer):TMathNode;
begin
  Result:=nil; if FFieldIndex<>nil then Result:=FFieldIndex.Find(ID);
end;
function TParagraphDraft.AnchorFor(ID:Integer):Integer;
var N:TMathNode;
begin
  Result:=-1; if (FLayout=nil) or (Length(FLayout.Anchors)=0) or (ID<0) then Exit;
  N:=FieldByID(ID); if N<>nil then Result:=FLayout.AnchorIndex(MathSourceOffset(N),FSource,False,N.Text='');
end;
procedure TParagraphDraft.StyleBox(Box:TDraftBox; Index:Integer);
var A:TTeXAnchor;
begin
  if (Index<0) or (FLayout=nil) then Exit;
  A:=FLayout.Anchors[Index];
  if (A.SourceLength>0) and (FTextStyleDepth=0) then
  begin
    Box.FontName:=A.FontName; Box.FontStyle:=A.Style+FDefaultStyle; Box.Color:=A.Color;
    Box.PixelHeight:=Max(1,Round(A.FontHeight*FScale));
  end;
  Box.Art.Anchor:=Rect(Round(A.Bounds.Left*FScale),Round(A.Bounds.Top*FScale),
    Round(A.Bounds.Right*FScale),Round(A.Bounds.Bottom*FScale));
  SelectBoxFont(Box);
  Box.W:=TeXTextWidth(FCanvas,Box.Text);
  Box.H:=Max(1,Box.Art.Anchor.Bottom-Box.Art.Anchor.Top); Box.Baseline:=Box.H*4 div 5;
  Box.Anchored:=Box.FirstChar=A.FirstChar;
end;
{$I mathdisplays.inc}
function TParagraphDraft.InkTop(Box:TDraftBox):Integer;
var I,Top:Integer; Child:TDraftBox;
begin
  Result:=0;
  if Box.HasInkMetric then Exit(Max(0,Box.Baseline-Box.InkAbove));
  if Box.Shape=5 then begin
    if Box.Children.Count>0 then Exit(Max(0,TDraftBox(Box.Children[0]).Y+InkTop(TDraftBox(Box.Children[0]))-2));
    Exit;
  end;
  if Box.Shape<>0 then Exit;
  if Box.Children.Count=0 then
  begin
    if Box.Text='' then Exit;
    { Font ascenders include room above ordinary glyphs. Do not count that
      leading as the visible clearance below a fraction rule. }
    if (Length(Box.Text)=1) and (Box.Text[1] in ['a','c','e','m','n','o','r','s','u','v','w','x','z']) then
      Exit(Max(0,Box.Baseline-Round(MeasureEm(Box.Size)*0.48)));
    Exit(Max(0,Box.Baseline-Round(MeasureEm(Box.Size)*0.72)));
  end;
  Result:=Box.H;
  for I:=0 to Box.Children.Count-1 do
  begin
    Child:=TDraftBox(Box.Children[I]);
    if (Child.Children.Count=0) and (Child.Text='') and (Child.Shape=0) and not Child.HasInkMetric then Continue;
    Top:=Child.Y+InkTop(Child); Result:=Min(Result,Top);
  end;
  if Result=Box.H then Result:=0;
end;
function TParagraphDraft.InkBottom(Box:TDraftBox):Integer;
var I:Integer; B:TDraftBox;
begin
  if Box.HasInkMetric then Exit(Box.Baseline+Box.InkBelow);
  Result:=Box.H; if Box.Children.Count=0 then Exit;
  if Box.Shape<>0 then Exit;
  Result:=0;
  for I:=0 to Box.Children.Count-1 do begin
    B:=TDraftBox(Box.Children[I]); if (B.Text='') and (B.Children.Count=0) and (B.Shape=0) and not B.HasInkMetric then Continue;
    Result:=Max(Result,B.Y+InkBottom(B));
  end;
end;
function TParagraphDraft.DelimiterKind(const Token:string):string;
var Info:TMacroInfo; Name:string;
begin
  Result:='';
  Name:=Trim(Token);
  if (Macros<>nil) and (Copy(Name,1,1)='\') then begin
    Info:=Macros.Find(Copy(Name,2,MaxInt));
    if (Info<>nil) and (Info.GlyphFont<>'') and (Info.DelimiterFont<>'') then
      Exit('font-delimiter-'+SymbolFont(Info.GlyphFont)+':'+IntToStr(Info.GlyphCode)+':'+
        SymbolFont(Info.DelimiterFont)+':'+IntToStr(Info.DelimiterCode));
  end;
  case Trim(Token) of
    '(' : Result:='paren-open'; ')' : Result:='paren-close';
    '[','\lbrack':Result:='square-open'; ']','\rbrack':Result:='square-close';
    '\{','\lbrace':Result:='brace-open'; '\}','\rbrace':Result:='brace-close';
    '\langle','<':Result:='angle-open'; '\rangle','>':Result:='angle-close';
    '\lfloor':Result:='floor-open'; '\rfloor':Result:='floor-close';
    '\lceil':Result:='ceil-open'; '\rceil':Result:='ceil-close';
    '|','\vert','\lvert','\rvert':Result:='vert';
    '\|','\Vert','\lVert','\rVert':Result:='Vert';
    else if (Trim(Token)<>'') and (Trim(Token)<>'.') then Result:='delimiter-'+Trim(Token);
  end;
end;
procedure SizeSingleDelimiter(Box:TDraftBox; Index:Integer; Em,Height:Double);
begin
  Box.TextEm:=Em;
  if Index>=0 then begin
    Box.MeasureWidth(TeXGlyphMetrics[Index].Advance*Em);
    Box.H:=Ceil(TeXGlyphMetrics[Index].Height*Em);
  end else begin
    Box.W:=Max(6,Round(Em*EnsureRange(0.26+0.13*Height,0.39,0.76)));
    Box.H:=Max(8,Round(Em*Height));
  end;
  if Box.Text[1]='.' then begin
    Box.RightGlyph:=Index; Box.Art.RightWidth:=Box.W;
  end else begin
    Box.LeftGlyph:=Index; Box.Art.LeftWidth:=Box.W;
  end;
  Box.Baseline:=Round(Box.H/2+Em*0.25); Box.HasInkMetric:=True;
  Box.InkAbove:=Box.Baseline; Box.InkBelow:=Box.H-Box.Baseline;
  Box.SetAtomicStops(Box.CharCount);
end;

function TParagraphDraft.SingleDelimiter(Node:TMathNode; const Token:string; Size:Integer; Height:Double):TDraftBox;
var Index:Integer; Em:Double; Closing:Boolean;
begin
  Em:=MathPixels(Size);
  if Token='.' then begin
    Result:=TDraftBox.Create; Result.ID:=Node.ID;
    if Pos('\middle',Node.Text)=1 then Result.MeasureWidth(NullDelimiterPixels)
    else Result.H:=Round(Em*Height);
    Result.Baseline:=Round(Result.H/2+Em*0.25);
    Result.SetAtomicStops(UTF8Length(Node.Text)); Exit;
  end;
  Index:=ChooseTeXGlyph(DelimiterKind(Token),Height,@FMathSize);
  Closing:=False;
  if Index<0 then case Token of
    ')',']','\rbrack','\rbrace','\}','\rangle','>','\rfloor','\rceil',
    '\rrbracket','\rrfloor','\rrceil','\rvert','\rVert':Closing:=True;
    '(','[','\lbrack','\lbrace','\{','\langle','<','\lfloor','\lceil',
    '\llbracket','\llfloor','\llceil','\lvert','\lVert','\vert','\Vert','|','\|':;
    else Exit(nil);
  end;
  Result:=TDraftBox.Create; Result.Color:=FDefaultColor; Result.Shape:=5;
  Result.Size:=Size; Result.ID:=Node.ID;
  Result.MiddleDelimiter:=Pos('\middle',Node.Text)=1;
  Result.CharCount:=UTF8Length(Node.Text);
  if Closing then Result.Text:='.'+#1+Token else Result.Text:=Token+#1+'.';
  SizeSingleDelimiter(Result,Index,Em,Height);
end;
function TParagraphDraft.MathSymbols(Level:Integer):TTeXFontMetric;
var Optical:Integer;
begin
  Optical:=EnsureRange(MathFontPoints(Level),5,10);
  Result:=FSymbolMetrics[Optical];
  if Result=nil then begin
    Result:=TeXFontMetric(TeXOpticalFont('cmsy',Optical));
    FSymbolMetrics[Optical]:=Result;
  end;
end;
function TParagraphDraft.MathPixels(Size:Integer):Double;
begin
  Result:=MeasureEm(Size);
  if Size=MathFontSize(FMathSize.Level) then
    Result:=FPointPixels*FMathSize.ExactPoints(FMathSize.Level);
end;
function TParagraphDraft.ScriptSpacePixels:Double;
begin
  Result:=0.5;
  if (TeXEngine='lualatex') and (Context<>nil) and (Context.ActiveSource<>'') then
    Result:=Context.LuaScriptSpace/ScaledPointsPerPoint
  else if (Macros<>nil) and (lmScriptSpace in Macros.Lengths.Known) then
    Result:=Macros.Lengths.Values[lmScriptSpace]/ScaledPointsPerPoint;
  Result*=FPointPixels;
end;
function TParagraphDraft.MathQuad(Size:Integer):Double;
begin
  Result:=MathPixels(Size)*MathSymbols(FMathSize.Level).Dimension(6,1);
end;
function TParagraphDraft.NullDelimiterPixels:Double;
begin
  Result:=1.2;
  if (Macros<>nil) and (lmNullDelimiter in Macros.Lengths.Known) then
    Result:=Macros.Lengths.Values[lmNullDelimiter]/ScaledPointsPerPoint;
  Result:=Result*FPointPixels;
end;
function TParagraphDraft.DelimitedBox(Body:TDraftBox; const Left,Right:string; Size,ID:Integer;
  Stretch:Boolean; Minimum:Double; OmitNull:Boolean):TDraftBox;
var Em,Needed,LeftAdvance,RightAdvance,Above,Below,HalfSpan:Double; Top,Bottom,GlyphHeight,Shift,I,Extra,OldWidth:Integer;
    Child:TDraftBox; Token:string;
  procedure MeasureSide(Index:Integer);
  begin
    if Index>=0 then with TeXGlyphMetrics[Index] do begin
      GlyphHeight:=Max(GlyphHeight,Round(Height*Em));
      HalfSpan:=Max(HalfSpan,(TeXHeight+TeXDepth)*Em/2);
    end;
  end;
  function SideWidth(Index:Integer; const Token:string):Double;
  begin
    if Trim(Token)='.' then begin
      if OmitNull then Exit(0);
      Exit(NullDelimiterPixels);
    end;
    if Index<0 then begin
      if Stretch then Exit(Max(5,Round(Em*EnsureRange(0.26+0.13*Needed,0.39,0.76))));
      Exit(Max(5,Round(Em*0.39)));
    end;
    Result:=Max(2.0,TeXGlyphMetrics[Index].Advance*Em);
  end;
begin
  Em:=MathPixels(Size);
  Above:=MathExtent(Body,True); Below:=MathExtent(Body,False);
  Needed:=Minimum;
  if Needed<=0 then begin
    Needed:=2*Max(Above-Em*0.25,Below+Em*0.25)/Max(1,Em);
    Needed:=Max(Needed*0.901,Needed-5/FMathSize.ExactPoints(FMathSize.Level));
  end;
  Result:=TDraftBox.Create; Result.Color:=FDefaultColor; Result.Shape:=5; Result.Text:=Left+#1+Right; Result.ID:=ID; Result.Size:=Size;
  if Stretch then begin
    Result.LeftGlyph:=ChooseTeXGlyph(DelimiterKind(Left),Needed,@FMathSize);
    Result.RightGlyph:=ChooseTeXGlyph(DelimiterKind(Right),Needed,@FMathSize);
  end else begin
    Result.LeftGlyph:=ChooseTeXGlyph('fixed-'+DelimiterKind(Left),0,@FMathSize);
    Result.RightGlyph:=ChooseTeXGlyph('fixed-'+DelimiterKind(Right),0,@FMathSize);
  end;
  Result.TextEm:=Em;
  LeftAdvance:=SideWidth(Result.LeftGlyph,Left); RightAdvance:=SideWidth(Result.RightGlyph,Right);
  Result.Art.LeftWidth:=Round(LeftAdvance); Result.Art.RightWidth:=Round(RightAdvance);
  GlyphHeight:=0; HalfSpan:=0;
  MeasureSide(Result.LeftGlyph); MeasureSide(Result.RightGlyph);
  { Resolve \middle against the same measured list as \left and \right.
    Its new advance shifts only the following atoms. }
  if Stretch then begin
    Extra:=0;
    for I:=0 to Body.Children.Count-1 do begin
      Child:=TDraftBox(Body.Children[I]); Inc(Child.X,Extra);
      if not Child.MiddleDelimiter then Continue;
      if Child.Text[1]='.' then Token:=Copy(Child.Text,3,MaxInt)
      else Token:=Copy(Child.Text,1,Length(Child.Text)-2);
      OldWidth:=Child.W;
      SizeSingleDelimiter(Child,ChooseTeXGlyph(DelimiterKind(Token),Needed,@FMathSize),Em,Needed);
      Child.Y:=Body.Baseline-Child.Baseline;
      Inc(Extra,Child.W-OldWidth); MeasureSide(Child.LeftGlyph); MeasureSide(Child.RightGlyph);
    end;
    Inc(Body.W,Extra);
  end;
  Top:=Min(0,Body.Baseline-Round(Em*0.25)-GlyphHeight div 2);
  Bottom:=Max(Body.H,Body.Baseline-Round(Em*0.25)+(GlyphHeight+1) div 2); Shift:=-Top;
  Body.X:=Result.Art.LeftWidth; Body.Y:=Shift; Result.Children.Add(Body);
  Result.MeasureWidth(Body.NaturalWidth+LeftAdvance+RightAdvance); Result.H:=Bottom+Shift;
  Result.Baseline:=Body.Baseline+Shift;
  Result.HasInkMetric:=True;
  Result.InkAbove:=Round(Max(Above,HalfSpan+Em*0.25));
  Result.InkBelow:=Round(Max(Below,HalfSpan-Em*0.25));
end;
function TParagraphDraft.MathFontPoints(Level:Integer):Integer;
begin Result:=FMathSize.Points(Level); end;
function TParagraphDraft.MathFontSize(Level:Integer):Integer;
begin Result:=Max(1,Round(FPointPixels*FMathSize.ExactPoints(Level)/FEmFactor)); end;
function MathFamily(const Family:string):string;
begin
  { Standard math alphabets use OT1 even when the text encoding is TU. }
  case Family of
    'lmr':Result:='cmr';
    'lmss':Result:='cmss';
    'lmtt':Result:='cmtt';
    else Result:=Family;
  end;
end;
procedure TParagraphDraft.UseOperatorFont;
begin
  FDefaultFont:='Latin Modern Roman'; FDefaultStyle:=[]; FDefaultHeight:=0;
  FTextStyle.Family:=MathFamily(FTextStyle.Roman);
  if (FBeamerTheme<>nil) and FBeamerTheme.Settings.Enabled and not FBeamerTheme.Settings.SerifMath then
    FTextStyle.Family:=MathFamily(FTextStyle.Sans);
  FTextStyle.Series:='m'; FTextStyle.Shape:='n'; FTextStyle.Encoding:='OT1';
  FTextStyle.Points:=FMathSize.ExactPoints(FMathSize.Level);
  Inc(FTextStyleDepth);
end;
function TParagraphDraft.MathFontGlyph(const Token:string):Integer;
var Family,Series,Shape,Font,SymbolFamily:string; Code:Integer; Sans,Letter,Symbol:Boolean;
begin
  Result:=-1;
  Sans:=(FBeamerTheme<>nil) and FBeamerTheme.Settings.Enabled and not FBeamerTheme.Settings.SerifMath;
  Letter:=(Length(Token)=1) and (Token[1] in ['a'..'z','A'..'Z','0'..'9']);
  Symbol:=False;
  if Letter then Code:=Ord(Token[1])
  else if Sans or (FMathStyle<>'') then Symbol:=TeXSymbol(Token,SymbolFamily,Code);
  Family:=''; Series:='m'; Shape:='n';
  case FMathStyle of
    '':if Sans and (Letter or (Symbol and (SymbolFamily='cmr'))) then begin
      Family:=FTextStyle.Sans;
      if Letter and not (Token[1] in ['0'..'9']) then Shape:='it';
    end;
    '\mathrm':Family:=FTextStyle.Roman;
    '\mathsf':Family:=FTextStyle.Sans;
    '\mathtt':Family:=FTextStyle.Mono;
    '\mathbf','\mathit':begin
      Family:=FTextStyle.Roman; if Sans then Family:=FTextStyle.Sans;
      if FMathStyle='\mathbf' then Series:='bx' else Shape:='it';
    end;
    '\mathbb','\mathfrak','\mathscr','\mathcal':
      if Letter then begin
        Font:=Copy(FMathStyle,2,MaxInt);
        if FMathSize.Level>0 then Font:=Font+'-'+IntToStr(MathFontPoints(FMathSize.Level));
        Exit(ChooseTeXGlyph(Font+'-'+Token));
      end;
    else Exit;
  end;
  { Math alphabets change variable-family letters and digits, not binary
    operators or ordinary Greek symbols. Uppercase Greek uses OT1 slots 0..10. }
  if (FMathStyle<>'') and not (Letter or (Symbol and (SymbolFamily='cmr') and (Code<=10))) then begin
    Family:=''; Series:='m'; Shape:='n';
    if Sans and Symbol and (SymbolFamily='cmr') then Family:=FTextStyle.Sans;
  end;
  if Family<>'' then begin
    Font:=TextFontShape(MathFamily(Family),Series,Shape,MathFontPoints(FMathSize.Level),'OT1');
    Result:=ChooseTeXGlyph('text-'+Font+'-'+IntToStr(Code)); if Result>=0 then Exit;
  end;
  if (Token<>'') and (Token[1]='\') then Result:=ChooseTeXGlyph('math-symbol-'+IntToStr(MathFontPoints(FMathSize.Level))+'-'+Copy(Token,2,MaxInt))
  else Result:=ChooseTeXGlyph('math-default-'+IntToStr(MathFontPoints(FMathSize.Level))+'-'+Token);
end;
function MathPairKern(Left,Right:Integer):Double;
var Font:TTeXFontMetric; Previous,Current:^TNativeTeXGlyph;
begin
  Result:=0;
  Previous:=@TeXGlyphMetrics[Left]; Current:=@TeXGlyphMetrics[Right];
  if (Length(Previous^.Parts)<>1) or (Length(Current^.Parts)<>1) or
     (Previous^.Parts[0].Font<>Current^.Parts[0].Font) then Exit;
  Font:=TeXFontMetric(Previous^.Parts[0].Font);
  Result:=Font.KernBetween(Previous^.Parts[0].Code,Current^.Parts[0].Code);
  if (Length(Font.Parameters)>1) and (Font.Parameters[1]<>0) then
    Result:=Result-Previous^.MathItalic;
end;
function TParagraphDraft.MathTextBox(Node:TMathNode; Size:Integer):TDraftBox;
var P,Bytes,I,Index,Count,Previous,N:Integer; Ch:string; B:TDraftBox;
    Width,Em:Double;
begin
  Count:=UTF8Length(Node.Text);
  if Count=1 then begin
    Index:=MathFontGlyph(Node.Text); if Index<0 then Exit(nil);
    Result:=MathGlyphBox(Index,Node.ID,Size,1); Result.Text:=Node.Text; Exit;
  end;
  Result:=TDraftBox.Create; Result.Color:=FDefaultColor; Result.ID:=Node.ID;
  Result.Size:=Size; Result.CharCount:=Count;
  SetLength(Result.Stops,Result.CharCount+1); P:=1; I:=0;
  SetLength(Result.Text,Length(Node.Text)); N:=0; Previous:=-1; Width:=0; Em:=MathPixels(Size);
  while P<=Length(Node.Text) do begin
    Bytes:=Min(Max(1,UTF8CodepointSize(PChar(Node.Text)+P-1)),Length(Node.Text)-P+1);
    Ch:=Copy(Node.Text,P,Bytes); Inc(P,Bytes); Inc(I);
    if Ch[1] in [' ',#9,#10,#13] then begin Result.Stops[I]:=Round(Width); Continue; end;
    Index:=MathFontGlyph(Ch);
    if Index<0 then begin FreeAndNil(Result); Exit; end;
    if Previous>=0 then Width:=Width+Em*MathPairKern(Previous,Index);
    B:=MathGlyphBox(Index,-1,Size,0); B.Text:=Ch;
    Move(Ch[1],Result.Text[N+1],Bytes); Inc(N,Bytes);
    B.X:=Round(Width); Result.Stops[I-1]:=B.X; Width:=Width+B.NaturalWidth;
    Result.Baseline:=Max(Result.Baseline,B.Baseline);
    Result.Children.Add(B); Result.Stops[I]:=Round(Width); Previous:=Index;
  end;
  SetLength(Result.Text,N); Result.MeasureWidth(Width);
  for I:=0 to Result.Children.Count-1 do begin
    B:=TDraftBox(Result.Children[I]); B.Y:=Result.Baseline-B.Baseline; Result.H:=Max(Result.H,B.Y+B.H);
  end;
end;
function TParagraphDraft.MeasureEm(Size:Integer):Double;
begin Result:=Size*FEmFactor; end;
function TParagraphDraft.ExtensionEm:Double;
begin
  Result:=FMathSize.ExtensionPoints*FPointPixels;
end;
function TParagraphDraft.ExtensionParameter(Index:Integer; Default:Double):Double;
begin
  Result:=TeXFontMetric(FMathSize.ExtensionFont).Dimension(Index,Default)*ExtensionEm;
end;
function TParagraphDraft.StyledChild(Node:TMathNode; Level:Integer; Cramped:Boolean; Display:Boolean):TDraftBox;
var OldDisplay,OldCramped:Boolean; OldLevel:Integer;
begin
  OldDisplay:=FDisplayMath; OldLevel:=FMathSize.Level; OldCramped:=FCramped;
  FDisplayMath:=Display; FMathSize.Level:=Level; FCramped:=Cramped;
  try Result:=MathBox(Node,MathFontSize(Level));
  finally FDisplayMath:=OldDisplay; FMathSize.Level:=OldLevel; FCramped:=OldCramped; end;
end;
function TParagraphDraft.ScriptBox(Node:TMathNode):TDraftBox;
begin
  Result:=StyledChild(Node,Min(2,FMathSize.Level+1),FCramped or ((Node.Prefix<>'') and (Node.Prefix[1]='_')));
end;
function TParagraphDraft.MathExtent(Box:TDraftBox; Above:Boolean):Double;
var Child:TDraftBox; I:Integer; Offset:Double;
begin
  { A math list is packed to its TeX metrics. Canvas leading and glyph
    overhang belong to the painted bounds, outside the measured list. }
  if (Box.Shape=0) and (Box.Children.Count>0) and not Box.HasInkMetric then begin
    Result:=0;
    for I:=0 to Box.Children.Count-1 do begin
      Child:=TDraftBox(Box.Children[I]);
      if (Child.Shape=0) and (Child.Text='') and (Child.Children.Count=0) and not Child.HasInkMetric then Continue;
      Offset:=Box.Baseline-Child.Y-Child.Baseline+Child.ShiftFraction/32768;
      if not Above then Offset:=-Offset;
      Result:=Max(Result,MathExtent(Child,Above)+Offset);
    end;
  end else if (Box.Shape=8) and (Box.Glyph>=0) and (Box.TextEm>0) then begin
    if Above then Result:=TeXGlyphMetrics[Box.Glyph].TeXHeight*Box.TextEm
    else Result:=TeXGlyphMetrics[Box.Glyph].TeXDepth*Box.TextEm;
  end else if Box.TextRun.Valid and (Box.TextEm>0) then begin
    if Above then Result:=Box.TextRun.Height*Box.TextEm else Result:=Box.TextRun.Depth*Box.TextEm;
  end else if Box is TMeasuredMathBox then begin
    if Above then Result:=TMeasuredMathBox(Box).Ascent else Result:=TMeasuredMathBox(Box).Descent;
  end else if Box.HasInkMetric then begin
    if Above then Result:=Box.InkAbove else Result:=Box.InkBelow;
  end else if Above then Result:=Box.Baseline-InkTop(Box) else Result:=InkBottom(Box)-Box.Baseline;
end;
procedure TParagraphDraft.PositionScripts(Base,Upper,Lower:TDraftBox; Size:Integer; Character:Boolean);
var Symbols,ScriptSymbols:TTeXFontMetric; Level:Integer;
    Em,ScriptEm,NucleusHeight,NucleusDepth,XHeight,Up,Down,Gap,RaiseBy,UpperDepth,LowerHeight,Rule:Double;
begin
  { TeX make_scripts. Composite nuclei use the next style's drop values.
    The minimum clearance for paired scripts is four rule thicknesses. }
  Level:=Min(2,FMathSize.Level+1); Em:=MathPixels(Size); Symbols:=MathSymbols(FMathSize.Level);
  XHeight:=Abs(Symbols.Dimension(5,0.430556))*Em; Up:=0; Down:=0;
  if not Character then begin
    ScriptEm:=FPointPixels*FMathSize.ExactPoints(Level);
    ScriptSymbols:=MathSymbols(Level);
    NucleusHeight:=MathExtent(Base,True); NucleusDepth:=MathExtent(Base,False);
    if (Base.Shape=8) and (Base.Glyph>=0) then begin
      NucleusHeight:=NucleusHeight+(Em-Base.TextEm)*0.25;
      NucleusDepth:=NucleusDepth-(Em-Base.TextEm)*0.25;
    end;
    Up:=NucleusHeight-ScriptEm*ScriptSymbols.Dimension(18,0.386108);
    Down:=NucleusDepth+ScriptEm*ScriptSymbols.Dimension(19,0.05);
  end;
  if Upper<>nil then begin
    if FCramped then Up:=Max(Up,Symbols.Dimension(15,0.288889)*Em)
    else if FDisplayMath then Up:=Max(Up,Symbols.Dimension(13,0.412892)*Em)
    else Up:=Max(Up,Symbols.Dimension(14,0.362892)*Em);
    UpperDepth:=MathExtent(Upper,False);
    Up:=Max(Up,UpperDepth+XHeight/4);
  end;
  if Lower<>nil then begin
    LowerHeight:=MathExtent(Lower,True);
    if Upper=nil then
      Down:=Max(Down,Max(Symbols.Dimension(16,0.15)*Em,LowerHeight-XHeight*0.8))
    else begin
      Down:=Max(Down,Symbols.Dimension(17,0.247217)*Em);
      Rule:=ExtensionParameter(8,0.04);
      Gap:=4*Rule-(Up-UpperDepth+Down-LowerHeight);
      if Gap>0 then begin
        RaiseBy:=Max(0.0,XHeight*0.8-Up+UpperDepth);
        Up:=Up+RaiseBy; Down:=Down+Gap-RaiseBy;
      end;
    end;
    Lower.Y:=Round(Down)-Lower.Baseline;
    Lower.ShiftFraction:=Round((Round(Down)-Down)*32768);
  end;
  if Upper<>nil then begin
    Upper.Y:=-Round(Up)-Upper.Baseline;
    Upper.ShiftFraction:=Round((Up-Round(Up))*32768);
  end;
end;
function TParagraphDraft.FractionBox(Node:TMathNode; First,Size:Integer):TDraftBox;
var Numerator,Denominator,Stack:TDraftBox; Symbols:TTeXFontMetric;
    L,R,Alignment,Thickness:string; OldLevel,ChildLevel,Style:Integer;
    Display,Continued,SingleSize:Boolean;
    Axis,DefaultRule,Rule,Em,Scale,Clearance,Up,Down,Depth,PartHeight,Width,Padding,Span:Double;
  function Param(I:Integer):string;
  begin Result:=Trim(ArgumentContent(TMathNode(Node.Children[I]))); end;
begin
  { AMS fraction forms select a style and delimiters around the same
    numerator and denominator construction in TeX's make_fraction. }
  L:=''; R:=''; Thickness:=''; Alignment:=''; Style:=-1;
  Continued:=Node.Text='\cfrac';
  case Node.Text of
    '\dfrac','\dbinom','\cfrac':Style:=0;
    '\tfrac','\tbinom':Style:=1;
  end;
  if Node is TInfixFraction then begin
    L:=TInfixFraction(Node).Opening; R:=TInfixFraction(Node).Closing;
    Thickness:=TInfixFraction(Node).Thickness;
  end else if First=4 then begin
    L:=Param(0); R:=Param(1); Thickness:=Param(2); Style:=StrToIntDef(Param(3),-1);
  end else if Continued then begin
    if First=1 then Alignment:=Param(0);
  end else if (Node.Kind=mkBinomial) or (Node.Text='\binom') or (Node.Text='\dbinom') or
     (Node.Text='\tbinom') then begin
    L:='('; R:=')'; Thickness:='0pt';
  end;
  OldLevel:=FMathSize.Level; SingleSize:=FMathSize.SingleSizeDelimiter;
  Display:=FDisplayMath; Stack:=TMeasuredMathBox.Create;
  try
    if (Style>=0) and (Style<=3) then begin
      Display:=Style=0; FMathSize.Level:=Max(0,Style-1); Size:=MathFontSize(FMathSize.Level);
    end;
    Em:=MathPixels(Size); Scale:=FPointPixels;
    Symbols:=MathSymbols(FMathSize.Level); Axis:=Symbols.Dimension(22,0.25)*Em;
    DefaultRule:=ExtensionParameter(8,0.04);
    Rule:=DefaultRule;
    if Thickness='0pt' then Rule:=0
    else if (Thickness<>'') and (Scale>0) then
      Rule:=EnsureRange(TeXLength(Thickness,DraftLengths(FMathSize.ExactPoints(0)*Scale,0,Scale),
        Rule/Scale,[loExpression])*Scale,0,10000);
    if Display then begin
      ChildLevel:=0; Up:=Em*Symbols.Dimension(8,0.676508); Down:=Em*Symbols.Dimension(11,0.685951);
      Span:=Symbols.Dimension(20,2.39);
    end else begin
      ChildLevel:=Min(2,FMathSize.Level+1); Down:=Em*Symbols.Dimension(12,0.344841);
      if Rule>0 then Up:=Em*Symbols.Dimension(9,0.393732) else Up:=Em*Symbols.Dimension(10,0.443731);
      Span:=Symbols.Dimension(21,1);
    end;
    Numerator:=StyledChild(TMathNode(Node.Children[First]),ChildLevel,FCramped and (Style<0));
    Stack.Children.Add(Numerator);
    Denominator:=StyledChild(TMathNode(Node.Children[First+1]),ChildLevel,True);
    Stack.Children.Add(Denominator);
    Depth:=MathExtent(Numerator,False); PartHeight:=MathExtent(Denominator,True);
    if Continued then Depth:=Max(Depth,ClassBaseline(DocumentFontSize)*Scale*0.3);
    if Rule>0 then begin
      Clearance:=(1.5+2*Ord(Display))*Rule;
      Up:=Max(Up,Depth+Axis+Clearance); Down:=Max(Down,PartHeight-Axis+Clearance);
      Stack.Shape:=1; Stack.Art.AccentHeight:=Max(1,Round(Rule));
    end else begin
      Clearance:=(3+4*Ord(Display))*DefaultRule;
      Clearance:=Max(0.0,(Clearance+Depth+PartHeight-Up-Down)/2);
      Up:=Up+Clearance; Down:=Down+Clearance;
    end;
    Stack.Color:=FDefaultColor; Stack.Size:=Size;
    Padding:=0; if (L='') and (R='') then Padding:=NullDelimiterPixels;
    Width:=Max(Numerator.NaturalWidth,Denominator.NaturalWidth);
    Stack.Art.LeftWidth:=Round(Padding); if not Continued then Stack.Art.RightWidth:=Stack.Art.LeftWidth;
    Stack.MeasureWidth(Width+Padding*(2-Ord(Continued)));
    case Alignment of
      'l':Numerator.X:=Stack.Art.LeftWidth;
      'r':Numerator.X:=Round(Padding+Width-Numerator.NaturalWidth);
    else Numerator.X:=Round(Padding+(Width-Numerator.NaturalWidth)/2); end;
    Denominator.X:=Round(Padding+(Width-Denominator.NaturalWidth)/2);
    Numerator.Y:=-Round(Up)-Numerator.Baseline; Denominator.Y:=Round(Down)-Denominator.Baseline;
    Stack.Baseline:=Max(-Numerator.Y,-Denominator.Y); Stack.OffsetChildren(0,Stack.Baseline);
    Stack.Art.RuleY:=Stack.Baseline-Round(Axis);
    Stack.H:=Max(Numerator.Y+Numerator.H,Denominator.Y+Denominator.H);
    PartHeight:=MathExtent(Numerator,True);
    if Continued then PartHeight:=Max(PartHeight,ClassBaseline(DocumentFontSize)*Scale*0.7);
    TMeasuredMathBox(Stack).MeasureVertical(Up+PartHeight,Down+MathExtent(Denominator,False));
    if (L='') and (R='') then Result:=Stack
    else begin
      { AMS builds its delimiter pair in a separate text-sized math box. }
      if not (Node is TInfixFraction) then FMathSize.SingleSizeDelimiter:=False;
      Result:=DelimitedBox(Stack,L,R,Size,Node.ID,True,Span,
        (First=4) and ((TeXEngine='xelatex') or (TeXEngine='lualatex')));
    end;
    Stack:=nil;
  finally
    FMathSize.Level:=OldLevel; FMathSize.SingleSizeDelimiter:=SingleSize; Stack.Free;
  end;
end;
function TParagraphDraft.BraceBox(Node:TMathNode; Size:Integer):TDraftBox;
const Parts:array[0..1,0..3] of string=(('braceld','braceru','bracelu','bracerd'),
  ('bracelu','bracerd','braceld','braceru'));
var Body,Part:TDraftBox; OldDisplay:Boolean; OldLevel,I,Side,Gap,BraceHeight,Top,Base,Middle,GlyphIndex:Integer;
    Em:Double; Font:TTeXFontMetric;
begin
  OldDisplay:=FDisplayMath; OldLevel:=FMathSize.Level; FDisplayMath:=True; FMathSize.Level:=0;
  if OldLevel>0 then Size:=MathFontSize(0);
  try Body:=MathBox(TMathNode(Node.Children[0]),Size);
  finally FDisplayMath:=OldDisplay; FMathSize.Level:=OldLevel; end;
  { fontmath.ltx: a display-style nucleus, four CMEX brace parts, and a
    3pt kern on either side of the brace row. The operator always uses limits. }
  Em:=MeasureEm(Size); Font:=TeXFontMetric('cmex10');
  BraceHeight:=Max(1,Round(Font.Chars[$7A].Height*Em));
  Gap:=Max(1,Round(3*FPointPixels));
  Result:=TDraftBox.Create; Result.Shape:=9; Result.Text:=Node.Text; Result.ID:=Node.ID;
  Result.Size:=Size; Result.Color:=FDefaultColor; Result.Children.Add(Body);
  Result.W:=Max(Body.W,Round(4*Font.Chars[$7A].Width*Em)); Middle:=Result.W div 2;
  Body.X:=(Result.W-Body.W) div 2; Side:=Ord(Node.Text='\underbrace');
  if Side=1 then begin Top:=Body.H+Gap; Body.Y:=0; Result.H:=Top+BraceHeight+Gap; end
  else begin Top:=Gap; Body.Y:=2*Gap+BraceHeight; Result.H:=Body.Y+Body.H; end;
  Base:=Top+BraceHeight; Result.Baseline:=Body.Y+Body.Baseline;
  Result.HasInkMetric:=True; Result.InkAbove:=Result.Baseline; Result.InkBelow:=Result.H-Result.Baseline;
  for I:=0 to 3 do begin
    GlyphIndex:=ChooseTeXGlyph('math-symbol-10-'+Parts[Side,I]);
    if GlyphIndex<0 then Continue;
    Part:=MathGlyphBox(GlyphIndex,-1,Size,0); Part.Y:=Base-Part.Baseline;
    case I of 0:Part.X:=0; 1:Part.X:=Middle-Part.W; 2:Part.X:=Middle; 3:Part.X:=Result.W-Part.W; end;
    Result.Children.Add(Part);
  end;
  Gap:=Round(Font.Chars[$7A].Width*Em);
  if Middle>2*Gap then begin
    SetLength(Result.Lines,2);
    Result.Lines[0].A:=Point(Gap,Base-BraceHeight div 2); Result.Lines[0].B:=Point(Middle-Gap,Base-BraceHeight div 2);
    Result.Lines[1].A:=Point(Middle+Gap,Base-BraceHeight div 2); Result.Lines[1].B:=Point(Result.W-Gap,Base-BraceHeight div 2);
    for I:=0 to 1 do Result.Lines[I].Width:=BraceHeight;
  end;
end;
function TParagraphDraft.MathChoiceArgument(Node:TMathNode; Level:Integer; Display:Boolean):TMathNode;
var Info:TMacroInfo; Name:string; Index:Integer;
begin
  Result:=nil; if (Node.Kind<>mkCommand) or (Node.Children.Count<>4) then Exit;
  Name:=Trim(Node.Text); Info:=nil;
  if Macros<>nil then Info:=Macros.Find(Copy(Name,2,MaxInt));
  if Info<>nil then begin
    if Info.Undefined then Exit;
    if Info.PreviewAdapter='mathchoice' then Name:='\mathchoice'
    else if Info.NativeName<>'' then Name:=Info.NativeName
    else if Info.Expandable and (Info.PackageSource='') then Exit;
  end;
  if Name<>'\mathchoice' then Exit;
  if Level>0 then Index:=Min(Level+1,3)
  else if Display then Index:=0 else Index:=1;
  Result:=TMathNode(Node.Children[Index]);
end;
function TParagraphDraft.SequenceBox(Node:TMathNode; First,Last,Size:Integer; LeadingOrd:Boolean;
  const SmashSides:string):TDraftBox;
const Spacing='0234000122*4000133**3**344*0400400*000000234000111*1111112341011';
var I,J,K,Above,Below,BaseX,PreviousClass,CurrentClass,NextClass,Gap:Integer;
    OldLevel,ChoiceLevel:Integer; ChoiceDisplay:Boolean; Items:TFPList;
    ItalicCorrection,AxisShift:Double;
    GroupStart,AtomWidth,ScriptStart,Overhang,LimitAbove,LimitBelow:Double;
    Base,Upper,Lower,B,PreviousGlyph,LastGlyph:TDraftBox; N,Next:TMathNode; Limits,Large,Brace,Integral,OldDisplay,OldCramped,HadScript,NativeMod,PreviousMod:Boolean; NativeName,OldMathStyle:string; Macro:TMacroInfo;
    SuppressGlue,Implication,AMSColon:Boolean; Space:TSpaceKind; GlueCount,BreakCount:Integer;
  function Item(Index:Integer):TMathNode;
  begin
    if Items=nil then Result:=TMathNode(Node.Children[Index]) else Result:=TMathNode(Items[Index]);
  end;
  function SingleGlyph(Box:TDraftBox):TDraftBox;
  var K:Integer; B:TDraftBox;
  begin
    Result:=nil;
    while Box.Shape=0 do begin
      B:=nil;
      for K:=0 to Box.Children.Count-1 do
        if TDraftBox(Box.Children[K]).W<>0 then begin
          if B<>nil then Exit;
          B:=TDraftBox(Box.Children[K]);
        end;
      if B=nil then Exit;
      Box:=B;
    end;
    if (Box.Shape=8) and (Box.Glyph>=0) then Result:=Box;
  end;
  procedure AddGlue(Offset,Child:Integer; Stretch,Shrink:Double);
  begin
    if (Stretch=0) and (Shrink=0) then Exit;
    if GlueCount=Length(Result.MathGlues) then SetLength(Result.MathGlues,Max(8,GlueCount*2));
    Result.MathGlues[GlueCount].Offset:=Offset; Result.MathGlues[GlueCount].Child:=Child;
    Result.MathGlues[GlueCount].Stretch:=Stretch; Result.MathGlues[GlueCount].Shrink:=Shrink;
    Inc(GlueCount);
  end;
  procedure AddSkip(Units:Integer; Adjustable:Boolean=True);
  var Mu:TTeXQuantity; Scale:Double;
  begin
    { amsmath's colon has explicit 2mu and 6mu skips. }
    if Units in [2,6] then begin
      Mu:=Default(TTeXQuantity); Mu.Value:=Units*ScaledPointsPerPoint;
      if Units=6 then Mu.Stretch:=ScaledPointsPerPoint;
    end else Mu:=MathSkip(RegistryLengths(Macros),Units);
    Scale:=MathQuad(Size)/(18*ScaledPointsPerPoint);
    Result.MeasureWidth(Result.NaturalWidth+Mu.Value*Scale);
    if Adjustable and (FMathSize.Level=0) then
      AddGlue(Result.W,Result.Children.Count,Mu.Stretch*Scale,Min(Max(0,Round(Mu.Value*Scale)),Mu.Shrink*Scale));
  end;
  procedure AddBoundary(Penalty:Integer; Glue:Boolean=False);
  begin
    if BreakCount=Length(Result.MathBreaks) then SetLength(Result.MathBreaks,Max(8,BreakCount*2));
    Result.MathBreaks[BreakCount].Offset:=Result.W; Result.MathBreaks[BreakCount].Child:=Result.Children.Count;
    Result.MathBreaks[BreakCount].Penalty:=Penalty;
    Result.MathBreaks[BreakCount].Glue:=Glue; Inc(BreakCount);
  end;
  procedure AppendChoice(A:TMathNode);
  var Branch:TMathNode; Index:Integer;
  begin
    if (A.Kind=mkCommand) and (A.Text='\ensuremath') and (A.Children.Count=1) then
      Branch:=TMathNode(A.Children[0])
    else begin
      Branch:=MathChoiceArgument(A,ChoiceLevel,ChoiceDisplay);
      { The choice node itself interrupts nonscript before TeX unwraps it. }
      if Branch<>nil then Items.Add(nil);
    end;
    if Branch<>nil then begin
      if (Branch.Kind=mkGroup) and (Branch.Children.Count=1) then Branch:=TMathNode(Branch.Children[0]);
      if Branch.Kind=mkRow then
        for Index:=0 to Branch.Children.Count-1 do AppendChoice(TMathNode(Branch.Children[Index]))
      else AppendChoice(Branch);
      Exit;
    end;
    Items.Add(A);
    if A.Kind=mkRaw then case A.Text of
      '\displaystyle':begin ChoiceLevel:=0; ChoiceDisplay:=True; end;
      '\textstyle':begin ChoiceLevel:=0; ChoiceDisplay:=False; end;
      '\scriptstyle':begin ChoiceLevel:=1; ChoiceDisplay:=False; end;
      '\scriptscriptstyle':begin ChoiceLevel:=2; ChoiceDisplay:=False; end;
    end;
  end;
  function ClassNumber(const Name:string):Integer;
  begin
    case Name of
      '\mathord':Result:=0; '\mathop':Result:=1; '\mathbin':Result:=2; '\mathrel':Result:=3;
      '\mathopen':Result:=4; '\mathclose':Result:=5; '\mathpunct':Result:=6; '\mathinner':Result:=7;
      else Result:=-1;
    end;
  end;
  function AtomClass(A:TMathNode):Integer;
  var V,Modifier:string; Info:TMacroInfo; P:Integer; BaseNode:TMathNode;
  begin
    if A=nil then Exit(-1);
    if (Node=FDisplayBody) and A.EquationMark then Exit(-1);
    Result:=0; V:=Trim(A.Text);
    if (FBeamerProjection<>nil) and (FBeamerProjection.State(A).Visibility=bvAbsent) then Exit(-1);
    if A.Kind=mkText then begin
      if V='' then Exit(-1);
      if V[1] in ['a'..'z','A'..'Z','0'..'9'] then Exit(0);
    end;
    if (A.Kind=mkGroup) and (A.Prefix<>'') and (A.Prefix[1] in ['^','_']) then Exit(-1);
    if (A.Children.Count=0) and (BeamerNodeRole(A)<>'') then Exit(-1);
    if A.Kind=mkRaw then begin
      P:=1; Modifier:=ReadTeXCommand(V,P);
      case Modifier of
        'displaystyle','textstyle','scriptstyle','scriptscriptstyle',
        'limits','nolimits','displaylimits','rm','sf','tt','bf','it':Exit(-1);
        'bigl','Bigl','biggl','Biggl':Exit(4);
        'bigr','Bigr','biggr','Biggr':Exit(5);
        'bigm','Bigm','biggm','Biggm':Exit(3);
      end;
    end;
    Info:=nil; if (Macros<>nil) and (A.Kind=mkCommand) then Info:=Macros.Find(Copy(V,2,MaxInt));
    if Info<>nil then begin
      if Info.PreviewName='smashoperator' then Exit(1);
      if Info.NativeName<>'' then V:=Info.NativeName;
      P:=ClassNumber(Info.SymbolClass); if P>=0 then Exit(P);
    end;
    if (A.Children.Count=2) and ((V='\overset') or (V='\underset') or (V='\stackrel')) then begin
      if V='\stackrel' then Exit(3);
      BaseNode:=TMathNode(A.Children[1]);
      while (BaseNode.Kind in [mkGroup,mkRow]) and (BaseNode.Children.Count=1) do
        BaseNode:=TMathNode(BaseNode.Children[0]);
      Exit(AtomClass(BaseNode));
    end;
    if (Info=nil) or (Info.PackageSource<>'') or (Info.NativeName<>'') or
       ((Info.Body='') and not Info.Expandable and not Info.Undefined) then begin
      if V='\bmod' then Exit(2);
      if (V='\pmod') or (V='\pod') then Exit(4);
    end;
    P:=ClassNumber(TeXSymbolClass(V)); if P>=0 then Exit(P);
    if (Pos('arrow',V)>0) or (Pos('harpoon',V)>0) or (V='\xlongequal') or (V='\mapsto') or (V='\iff') or (V='\implies') or (V='\impliedby') then Exit(3);
    P:=ClassNumber(V); if P>=0 then Exit(P);
    if (A.Kind=mkComment) or ((A.Kind=mkCommand) and (SourceSpaceKind(A.Text)<>skNone)) then Exit(-1);
    if (V='+') or (V='-') or (V=#226#136#146) or (V='*') or (V='\pm') or (V='\mp') or
       (V='\times') or (V='\cdot') or (V='\div') or (V='\cup') or (V='\cap') then Exit(2);
    if (V='=') or (V='<') or (V='>') or (V='\le') or (V='\leq') or (V='\ge') or
       (V='\geq') or (V='\ne') or (V='\neq') or (V='\approx') or (V='\sim') or
       (V='\in') or (V='\notin') or (V='\to') or (V='\rightarrow') then Exit(3);
    if (V='(') or (V='[') or (V='\{') or (Pos('\left',V)=1) then Exit(4);
    if (V=')') or (V=']') or (V='\}') or (Pos('\right',V)=1) then Exit(5);
    if (V=',') or (V=';') or (V='\colon') then Exit(6);
    if IsNamedMathOperator(V) or (V='\operatorname*') then Exit(1);
    if (V='\sum') or (V='\prod') or (V='\int') or (V='\oint') or (V='\lim') or
       (V='\underbrace') or (V='\overbrace') or
       (V='\sin') or (V='\cos') or (V='\tan') or (V='\log') or (V='\ln') or
       (V='\exp') or (V='\operatorname') then Exit(1);
  end;
begin
  Result:=TDraftBox.Create; I:=First; Above:=0; Below:=0; OldDisplay:=FDisplayMath;
  LimitAbove:=0; LimitBelow:=0;
  PreviousClass:=Ord(LeadingOrd)-1; PreviousMod:=False; PreviousGlyph:=nil;
  OldCramped:=FCramped; OldMathStyle:=FMathStyle; OldLevel:=FMathSize.Level; Items:=nil; SuppressGlue:=False; GlueCount:=0; BreakCount:=0;
  try
  try
    { TeX splices the selected mathchoice list into its surrounding list. }
    for K:=First to Last do if MathChoiceArgument(Item(K),FMathSize.Level,FDisplayMath)<>nil then begin
      Items:=TFPList.Create; ChoiceLevel:=FMathSize.Level; ChoiceDisplay:=FDisplayMath;
      for J:=First to Last do AppendChoice(TMathNode(Node.Children[J]));
      First:=0; Last:=Items.Count-1; I:=First; Break;
    end;
  while I<=Last do
  begin
    N:=Item(I);
    if N=nil then begin SuppressGlue:=False; Inc(I); Continue; end;
    if (Node=FDisplayBody) and N.EquationMark then begin Inc(I); Continue; end;
    if (N.Kind=mkRaw) and N.Hidden and (SourceSpaceKind(N.Text)=skIgnored) then begin Inc(I); Continue; end;
    Space:=skNone; if N.Kind=mkCommand then Space:=SourceSpaceKind(N.Text);
    if Space in [skGlue,skKern,skProtected,skConditional,skIgnored] then begin
      if (Space in [skConditional,skIgnored]) or (SuppressGlue and (Space in [skGlue,skKern])) then begin
        Base:=TDraftBox.Create; Base.ID:=N.ID; Base.Size:=Size;
        Base.CharCount:=UTF8Length(N.Text); Base.HasInkMetric:=True;
      end else Base:=MathBox(N,Size);
      if Space<>skIgnored then SuppressGlue:=(Space=skConditional) and (FMathSize.Level>0) and not SuppressGlue;
      if Base.InterCharacterGlue then AddBoundary(0,True);
      if Space<>skIgnored then PreviousGlyph:=nil;
      Base.X:=Result.W; Base.Y:=-Base.Baseline; Result.MeasureWidth(Result.NaturalWidth+Base.NaturalWidth);
      Result.Children.Add(Base);
      Inc(I); Continue;
    end;
    case N.Text of
      '\rm':FMathStyle:='\mathrm'; '\sf':FMathStyle:='\mathsf'; '\tt':FMathStyle:='\mathtt';
      '\bf':FMathStyle:='\mathbf'; '\it':FMathStyle:='\mathit';
    end;
    if (N.Text='\rm') or (N.Text='\sf') or (N.Text='\tt') or (N.Text='\bf') or (N.Text='\it') then begin Inc(I); Continue; end;
    if (N.Kind<>mkComment) and not ((N.Kind=mkText) and (Trim(N.Text)='')) then SuppressGlue:=False;
    if (N.Kind=mkRaw) and ((N.Text='\displaystyle') or (N.Text='\textstyle') or
       (N.Text='\scriptstyle') or (N.Text='\scriptscriptstyle')) then begin
      FCramped:=False; FDisplayMath:=N.Text='\displaystyle'; FMathSize.Level:=0;
      if N.Text='\scriptstyle' then FMathSize.Level:=1
      else if N.Text='\scriptscriptstyle' then FMathSize.Level:=2;
      Size:=MathFontSize(FMathSize.Level); Inc(I); Continue;
    end;
    if (N.Kind=mkRaw) and ((N.Text='\limits') or (N.Text='\nolimits') or (N.Text='\displaylimits')) then begin Inc(I); Continue; end;
    Base:=MathBox(N,Size); Base.Y:=-Base.Baseline;
    NativeName:=N.Text; Macro:=nil;
    if (Macros<>nil) and (N.Kind=mkCommand) then Macro:=Macros.Find(Copy(N.Text,2,MaxInt));
    if (Macro<>nil) and (Macro.PreviewName='smashoperator') then begin
      { mathtools emits \displaystyle in the surrounding math list. }
      FCramped:=False; FDisplayMath:=True; FMathSize.Level:=0; Size:=MathFontSize(0);
    end;
    if (Macro<>nil) and (Macro.NativeName<>'') then NativeName:=Macro.NativeName;
    NativeMod:=(N.Kind=mkCommand) and ((NativeName='\bmod') or (NativeName='\mod') or
      (NativeName='\pmod') or (NativeName='\pod')) and
      ((Macro=nil) or (Macro.PackageSource<>'') or (Macro.NativeName<>'') or
       ((Macro.Body='') and not Macro.Expandable and not Macro.Undefined));
    Brace:=(NativeName='\underbrace') or (NativeName='\overbrace');
    Integral:=(NativeName='\int') or (NativeName='\iint') or (NativeName='\iiint') or
      (NativeName='\iiiint') or (NativeName='\oint') or (NativeName='\idotsint');
    Large:=(N.Kind=mkCommand) and (Brace or (TeXLargeOperator(NativeName) and not Integral) or MathOperatorHasLimits(NativeName));
    if (Macro<>nil) and (Macro.SymbolClass='\mathop') and not Integral then Large:=True;
    if (Macro<>nil) and (Pos('\operatorname*{',Macro.Body)=1) then Large:=True;
    Limits:=Brace or (Large and FDisplayMath);
    Upper:=nil; Lower:=nil; J:=I+1;
    while J<=Last do
    begin
      Next:=Item(J);
      if Next=nil then Break;
      if (Next.Kind=mkRaw) and ((Next.Text='\limits') or (Next.Text='\nolimits') or (Next.Text='\displaylimits')) then
      begin Limits:=(Next.Text='\limits') or ((Next.Text='\displaylimits') and FDisplayMath); Inc(J); Continue; end;
      if (Next.Kind=mkText) and (Trim(Next.Text)='') then
      begin
        if Next.Text<>'' then begin Inc(J); Continue; end;
        if (J<Last) and (Item(J+1)<>nil) and (Item(J+1).Kind=mkGroup) and
          (Item(J+1).Prefix<>'') and
          (Item(J+1).Prefix[1] in ['^','_']) then begin Inc(J); Continue; end;
        Break;
      end;
      if (Next.Kind<>mkGroup) or (Next.Prefix='') or not (Next.Prefix[1] in ['^','_']) then Break;
      if Next.Prefix[1]='^' then
      begin if Upper<>nil then Break; Upper:=ScriptBox(Next); end
      else begin if Lower<>nil then Break; Lower:=ScriptBox(Next); end;
      Inc(J);
    end;
    CurrentClass:=AtomClass(N); NextClass:=-1;
    if (SmashSides<>'') and ((Upper<>nil) or (Lower<>nil)) then Limits:=True;
    if CurrentClass in [2,3] then
      for K:=J to Last do
      begin NextClass:=AtomClass(Item(K)); if NextClass>=0 then Break; end;
    if (CurrentClass=2) and (((PreviousClass<0) or (PreviousClass in [1,2,3,4,6])) or ((NextClass<0) or (NextClass in [3,5,6]))) then CurrentClass:=0;
    if NativeMod and (NativeName<>'\bmod') and (Result.W>0) then AddBoundary(0);
    Gap:=0;
    if (CurrentClass>=0) and (PreviousClass>=0) then
    begin
      { tex.web mlist_to_hlist keeps unconditional operator thin spaces
        in scripts; its other automatic spaces belong to text/display style. }
      case Spacing[PreviousClass*8+CurrentClass+1] of
        '1':if FMathSize.Level=0 then Gap:=3;
        '2':Gap:=3;
        '3':if FMathSize.Level=0 then Gap:=4;
        '4':if FMathSize.Level=0 then Gap:=5;
      end;
      { bmod's nonscript cancellation leaves a 5mu kern in scripts,
        where TeX inserts no automatic binary-operator glue. }
      if (FMathSize.Level>0) and ((NativeMod and (NativeName='\bmod')) or PreviousMod) then Gap:=0;
      if Gap<>0 then AddSkip(Gap,not ((NativeMod and (NativeName='\bmod')) or PreviousMod));
    end;
    Implication:=(NativeName='\iff') or (NativeName='\implies') or (NativeName='\impliedby');
    AMSColon:=(NativeName='\colon') and (Macros<>nil) and Macros.AMSMath;
    if Implication then AddSkip(5);
    if AMSColon then AddSkip(2);
    if CurrentClass>=0 then begin PreviousClass:=CurrentClass; PreviousMod:=NativeMod and (NativeName='\bmod'); end;
    if AMSColon then PreviousClass:=0;
    if NativeMod and ((NativeName='\pmod') or (NativeName='\pod')) then PreviousClass:=5;
    { TeX unwraps a single ordinary noad. Math alphabet groups with
      several letters keep their full dimensions for attaching scripts. }
    LastGlyph:=nil;
    if (N.Kind=mkText) or Base.SourceMapped or
       ((N.Kind=mkCommand) and (Copy(NativeName,1,5)='\math')) then
      LastGlyph:=SingleGlyph(Base);
    if (PreviousGlyph<>nil) and (LastGlyph<>nil) and (PreviousGlyph.TextEm=LastGlyph.TextEm) then
      Result.MeasureWidth(Result.NaturalWidth+LastGlyph.TextEm*MathPairKern(PreviousGlyph.Glyph,LastGlyph.Glyph));
    if Base.W<>0 then PreviousGlyph:=LastGlyph;
    if (Upper<>nil) or (Lower<>nil) then PreviousGlyph:=nil;
    GroupStart:=Result.NaturalWidth; BaseX:=Result.W; AtomWidth:=Base.NaturalWidth;
    ItalicCorrection:=0;
    if (Lower<>nil) or (Limits and (Upper<>nil)) then begin
      B:=LastGlyph;
      if (N.Kind=mkText) and (Base.Children.Count>0) then B:=TDraftBox(Base.Children[Base.Children.Count-1]);
      if (B=nil) and (Base.Shape=8) and (Base.Glyph>=0) then B:=Base;
      if (B<>nil) and (B.Glyph>=0) then ItalicCorrection:=TeXGlyphMetrics[B.Glyph].MathItalic*B.TextEm;
    end;
    if Limits then
    begin
      { TeX make_op: use the extension font's big_op_spacing parameters. }
      if Upper<>nil then AtomWidth:=Max(AtomWidth,Upper.NaturalWidth);
      if Lower<>nil then AtomWidth:=Max(AtomWidth,Lower.NaturalWidth);
      { mathtools keeps the limits centered on the operator. Either side
        can overlap adjacent material by half the excess limit width. }
      ScriptStart:=GroupStart+AtomWidth;
      if SmashSides<>'' then begin
        Overhang:=(AtomWidth-Base.NaturalWidth)/2;
        if Pos('l',SmashSides)>0 then begin
          GroupStart:=GroupStart-Overhang; ScriptStart:=ScriptStart-Overhang;
        end;
        if Pos('r',SmashSides)>0 then ScriptStart:=ScriptStart-Overhang;
      end;
      Result.MeasureWidth(ScriptStart);
      BaseX:=Round(GroupStart+(AtomWidth-Base.NaturalWidth)/2);
      AxisShift:=0;
      if (Base.Shape=8) and (Base.Glyph>=0) then AxisShift:=(MathPixels(Size)-Base.TextEm)*0.25;
      if Upper<>nil then
      begin
        Upper.X:=Round(GroupStart+(AtomWidth-Upper.NaturalWidth+ItalicCorrection)/2);
        Upper.Y:=-Upper.Baseline-Round(MathExtent(Base,True)+AxisShift+Max(ExtensionParameter(11,0.2),
          MathExtent(Upper,False)+ExtensionParameter(9,0.111111)));
      end;
      if Lower<>nil then
      begin
        Lower.X:=Round(GroupStart+(AtomWidth-Lower.NaturalWidth-ItalicCorrection)/2);
        Lower.Y:=-Lower.Baseline+Round(Max(0.0,MathExtent(Base,False)-AxisShift)+Max(ExtensionParameter(12,0.6),
          MathExtent(Lower,True)+ExtensionParameter(10,0.166667)));
      end;
      { Trim only the text leading that would intercept a limit click. }
      if Base.TextRun.Valid and Base.HasInkMetric then begin
        if Lower<>nil then Base.H:=Min(Base.H,Base.Baseline+Max(Lower.Y,Base.InkBelow));
        if Upper<>nil then begin
          Gap:=Max(0,Min(Base.Baseline-Base.InkAbove,Upper.Y+Upper.H-Base.Y));
          Inc(Base.Y,Gap); Dec(Base.Baseline,Gap); Dec(Base.H,Gap);
        end;
      end;
      if Upper<>nil then
        LimitAbove:=Max(LimitAbove,MathExtent(Upper,True)-Upper.Y-Upper.Baseline+ExtensionParameter(13,0.1));
      if Lower<>nil then
        LimitBelow:=Max(LimitBelow,MathExtent(Lower,False)+Lower.Y+Lower.Baseline+ExtensionParameter(13,0.1));
    end
    else
    begin
      { In TeX's make_scripts the subscript starts at the base advance.
        Only the superscript is shifted by the italic correction. }
      ScriptStart:=GroupStart+AtomWidth; AtomWidth:=ScriptStart-ItalicCorrection;
      if Lower<>nil then begin
        Lower.X:=Round(AtomWidth);
        AtomWidth:=AtomWidth+Lower.NaturalWidth;
      end;
      if Upper<>nil then begin
        Upper.X:=Round(ScriptStart);
        AtomWidth:=Max(AtomWidth,ScriptStart+Upper.NaturalWidth);
      end;
      Result.MeasureWidth(AtomWidth);
    end;
    { make_scripts adds scriptspace to the side scripts, once for a pair.
      Limits centered above and below an operator keep their natural width. }
    if not Limits and ((Upper<>nil) or (Lower<>nil)) then begin
      PositionScripts(Base,Upper,Lower,Size,(N.Kind=mkText) or (LastGlyph<>nil) or (Base is TMathChoiceBox) or
        ((Base.Shape=8) and not Integral and not Large));
      Result.MeasureWidth(Result.NaturalWidth+ScriptSpacePixels);
    end;
    Base.X:=BaseX; Result.Children.Add(Base);
    if Upper<>nil then Result.Children.Add(Upper);
    if Lower<>nil then Result.Children.Add(Lower);
    { Preserve separate baseline positions before and after scripts. }
    HadScript:=False;
    for K:=I+1 to J-1 do
    begin
      Next:=Item(K);
      if (Next.Kind=mkGroup) and (Next.Prefix<>'') and (Next.Prefix[1] in ['^','_']) then HadScript:=True;
      if (Next.Kind=mkText) and (Next.Text='') then
      begin
        B:=MathBox(Next,Size);
        if HadScript then B.X:=Result.W else B.X:=BaseX+Base.W;
        B.Y:=-B.Baseline; Result.Children.Add(B);
      end;
    end;
    if Implication then AddSkip(5);
    if AMSColon then AddSkip(6);
    { tex.web mlist_to_hlist inserts penalties after binary and relation
      noads (including their scripts), outside explicit math groups. }
    if (CurrentClass in [2,3]) and (NextClass>=0) and (NextClass<>3) then begin
      if NativeMod and (NativeName='\bmod') then AddBoundary(900)
      else if CurrentClass=2 then AddBoundary(700) else AddBoundary(500);
    end;
    I:=J;
  end;
  SetLength(Result.MathGlues,GlueCount); SetLength(Result.MathBreaks,BreakCount);
  for I:=0 to Result.Children.Count-1 do
  begin
    B:=TDraftBox(Result.Children[I]); Above:=Max(Above,-B.Y); Below:=Max(Below,B.Y+B.H);
  end;
  Above:=Max(Above,Round(LimitAbove)); Below:=Max(Below,Round(LimitBelow));
  Result.Baseline:=Above; Result.H:=Max(1,Above+Below);
  Result.OffsetChildren(0,Above);
  if (LimitAbove>0) or (LimitBelow>0) then begin
    Result.InkAbove:=Round(Max(LimitAbove,MathExtent(Result,True)));
    Result.InkBelow:=Round(Max(LimitBelow,MathExtent(Result,False)));
    Result.HasInkMetric:=True;
  end;
  except Result.Free; raise; end;
  finally
    Items.Free; FCramped:=OldCramped; FDisplayMath:=OldDisplay; FMathStyle:=OldMathStyle; FMathSize.Level:=OldLevel;
  end;
end;
function TParagraphDraft.LogoBox(Node:TMathNode; Size:Integer):TDraftBox;
var B:TDraftBox; Font:TTeXFontMetric; Base,OldHeight,OldDepth:Integer; OldHeading:Boolean;
    Points,OldPoints,Em,XHeight,THeight,Width,Kern,Small:Double;
    OldMathLeaf:Boolean; Run:TTeXTextRun; Name:string;
  procedure Place(Offset,Space:Double);
  begin
    Width+=Space*Em; B.X:=Round(Width); B.Y:=Base-B.Baseline-Round(Offset);
    Result.Children.Add(B); Width+=B.LineAdvance;
    Result.InkAbove:=Max(Result.InkAbove,Base-B.Y-B.Baseline+B.InkAbove);
    Result.InkBelow:=Max(Result.InkBelow,B.Y+B.Baseline+B.InkBelow-Base);
  end;
  procedure Letter(const Value:string; FontPoints,Offset,Space:Double; Mirror:Boolean=False);
  begin
    FTextStyle.Points:=FontPoints;
    B:=Leaf(Value,-1,Max(1,Round(Size*FontPoints/Points)),0);
    if Mirror then TransformBox(B,Size,'reflectbox','','');
    Place(Offset,Space);
  end;
  procedure Symbol(const Family:string; Code:Integer; Offset,Space:Double);
  var Index:Integer; Face:string; Metric:TTeXCharMetric;
  begin
    Face:=TeXOpticalFont(Family,Round(Points));
    Index:=ChooseTeXGlyph('text-'+Face+'-'+IntToStr(Code));
    if Index<0 then begin
      if Family='cmmi' then Letter('ε',Points,Offset,Space)
      else Letter(Chr(Code),Points,Offset,Space);
      Exit;
    end;
    B:=MathGlyphBox(Index,-1,Size,0);
    if B.TextEm>0 then B.Scale(Points*FPointPixels/B.TextEm);
    Metric:=TeXFontMetric(Face).Chars[Code];
    if Metric.Valid then B.MeasureWidth(Metric.Width*Points*FPointPixels);
    Place(Offset,Space);
  end;
begin
  Name:=TeXLogoName(Node.Text); if Name='' then Exit(nil);
  Width:=0; Kern:=0; Font:=nil;
  Result:=TDraftBox.Create; Result.ID:=Node.ID;
  OldHeight:=FDefaultHeight; OldHeading:=FInHeading; OldPoints:=FTextStyle.Points;
  OldMathLeaf:=FMathLeaf; OldDepth:=FTextStyleDepth;
  Points:=OldPoints;
  FInHeading:=False; FTextStyle.Points:=Points; FDefaultHeight:=0; FMathLeaf:=False; Inc(FTextStyleDepth);
  try
    B:=Leaf('T',-1,Size,0);
    Base:=B.Baseline; Em:=B.TextEm; THeight:=B.InkAbove; XHeight:=Em*0.430555;
    if B.TextRun.Valid then begin
      THeight:=B.TextRun.Height*Em;
      if B.TextFont<>'' then begin
        Font:=TeXFontMetric(B.TextFont);
        if Length(Font.Parameters)>4 then XHeight:=Font.Parameters[4]*Em;
        if Length(Font.Parameters)>5 then Em:=Font.Parameters[5]*Em;
      end else begin
        Run:=ShapeOpenType(B.TextOutlineFont,'x',B.TextFeatures); if Run.Valid then XHeight:=Run.Height*Em;
      end;
    end;
    Result.H:=B.H; B.Free;
    { hologo composes engine names from the same TeX and LaTeX marks. }
    case Name of
      'Xe','XeTeX','XeLaTeX':begin
        Letter('X',Points,0,0); Letter('E',Points,-0.5*XHeight,-0.1,True);
        if Name='XeLaTeX' then Kern:=-0.13 else Kern:=-0.15;
      end;
      'BibTeX':begin
        Small:=TextScriptPoints(Points,Directory,Macros);
        Letter('B',Points,0,0); Letter('I',Small,0,-0.05); Letter('B',Small,0,-0.025*Small/Points);
        Kern:=-0.08;
      end;
      'AmS','AmSTeX','AmSLaTeX':begin
        Symbol('cmsy',Ord('A'),0,0); Symbol('cmsy',Ord('M'),-0.5*XHeight,-0.1667);
        Symbol('cmsy',Ord('S'),0,-0.125);
        if Name<>'AmS' then Letter('-',Points,0,0);
      end;
      'plainTeX','PlainTeX':Letter(Copy(Name,1,5)+' ',Points,0,0);
      'teTeX','TeTeX':Letter(Copy(Name,1,2),Points,0,0);
      'MiKTeX','pdfTeX','PdfTeX','pdfLaTeX','PdfLaTeX','LuaTeX','LuaLaTeX':Letter(Copy(Name,1,3),Points,0,0);
    end;
    if (Name='LuaTeX') and (Font<>nil) then begin
      Kern:=Font.KernBetween(Ord('a'),Ord('T'));
      if Kern=0 then Kern:=Font.KernBetween(Ord('o'),Ord('T'));
      if Kern=0 then Kern:=Font.KernBetween(Ord('T'),Ord('o'));
      Kern:=Min(Kern,0);
    end;
    { ltlogos.dtx aligns the script-size A with the cap height of T. }
    if Pos('LaTeX',Name)>0 then begin
      Letter('L',Points,0,Kern);
      Letter('A',TextScriptPoints(Points,Directory,Macros),0,-0.36);
      B.Y:=Base-B.Baseline+B.InkAbove-Round(THeight);
      Result.InkAbove:=Max(Result.InkAbove,Round(THeight)); Kern:=-0.15;
    end;
    if (Name<>'Xe') and (Name<>'AmS') then begin
      Letter('T',Points,0,Kern);
      Letter('E',Points,-0.5*XHeight,-0.1667);
      Letter('X',Points,0,-0.125);
    end;
    if Name='LaTeXe' then begin
      Letter('2',Points,0,0.15);
      Symbol('cmmi',34,-MathSymbols(0).Dimension(16,0.15)*Em,0);
      Width+=ScriptSpacePixels;
    end;
    Result.MeasureWidth(Width);
  finally
    FDefaultHeight:=OldHeight; FInHeading:=OldHeading; FTextStyle.Points:=OldPoints;
    FMathLeaf:=OldMathLeaf; FTextStyleDepth:=OldDepth;
  end;
  Result.Baseline:=Base; Result.HasInkMetric:=True;
  Result.H:=Max(Result.H,Base+Result.InkBelow);
  Result.SetAtomicStops(UTF8Length(Node.Text));
end;
function TParagraphDraft.TextBox(Node:TMathNode; Size:Integer):TDraftBox;
var I,Above,Below,P,OldDepth:Integer; B:TDraftBox; S,OldFont,Command:string; OldStyle:TFontStyles; OldHeight:Integer; OldMathLeaf:Boolean; OldPoints:Double; OldTextStyle:TTeXTextStyle;
    SourceMap,RenderedStops:TCharStops;
  procedure NormalizeSpaces;
  var Input,Output,Bytes,SourceCount,VisibleCount:Integer; WasSpace:Boolean;
  begin
    if (Pos('  ',S)=0) and (Pos(#9,S)=0) and (Pos(#10,S)=0) and (Pos(#13,S)=0) then Exit;
    SetLength(SourceMap,UTF8Length(S)+1);
    SetLength(S,Length(Node.Text)); Input:=1; Output:=1; SourceCount:=0; VisibleCount:=0; WasSpace:=False;
    while Input<=Length(Node.Text) do begin
      Bytes:=Min(Max(1,UTF8CodepointSize(PChar(Node.Text)+Input-1)),Length(Node.Text)-Input+1);
      if Node.Text[Input] in [' ',#9,#10,#13] then begin
        if not WasSpace then begin S[Output]:=' '; Inc(Output); Inc(VisibleCount); end;
        WasSpace:=True;
      end else begin
        Move(Node.Text[Input],S[Output],Bytes); Inc(Output,Bytes); Inc(VisibleCount); WasSpace:=False;
      end;
      Inc(Input,Bytes); Inc(SourceCount); SourceMap[SourceCount]:=VisibleCount;
    end;
    SetLength(S,Output-1);
  end;
begin
  if Node.Kind in [mkDefinition,mkUnknownCommand,mkComment,mkDiagram,mkFormula] then Exit(MathBox(Node,Size));
  if Node.Kind in [mkTextCommand,mkCommand] then begin Result:=LogoBox(Node,Size); if Result<>nil then Exit; end;
  Result:=TextSymbolBox(Node,Size); if Result<>nil then Exit;
  Result:=TextAccentBox(Node,Size); if Result<>nil then Exit;
  Result:=PackageGlyphBox(Node,Size); if Result<>nil then Exit;
  Result:=NativeBox(Node,Size,nbText); if Result<>nil then Exit;
  if (Node.Text='\underline') and (Node.Children.Count=1) then
    Exit(BarBox(TextBox(TMathNode(Node.Children[0]),Size),Node.ID,False,True));
  OldFont:=FDefaultFont; OldStyle:=FDefaultStyle; OldHeight:=FDefaultHeight;
  OldTextStyle:=FTextStyle; OldDepth:=FTextStyleDepth;
  { Preserve the body family/style, but let script and fraction sizes scale. }
  if Node.Text='\text' then FDefaultHeight:=0;
  if (Node.Text='\operatorname') or (Node.Text='\operatorname*') then UseOperatorFont;
  P:=1; Command:=ReadTeXCommand(Node.Text,P);
  if IsTextFormat(Command) and (Command<>'underline') then begin
    ApplyTextStyle(FTextStyle,Node.Text,Directory); Inc(FTextStyleDepth); FDefaultStyle:=[]; UseTextFamily;
  end;
  if Node.Children.Count=0 then
  begin
    S:=Node.Text;
    if Node.Kind=mkText then NormalizeSpaces;
    if (Length(S)=2) and (S[1]='\') then begin
      S:=S[2]; SetLength(SourceMap,UTF8Length(Node.Text)+1);
      for I:=1 to High(SourceMap) do SourceMap[I]:=1;
    end;
    { Text inside mathematics uses the same text metrics and baseline as the
      body. Desktop italic ascenders must not replace TeX's text baseline. }
    OldMathLeaf:=FMathLeaf; FMathLeaf:=False; OldPoints:=FTextStyle.Points;
    if FMathSize.Level>0 then FTextStyle.Points:=FMathSize.Requested[FMathSize.Level];
    try Result:=Leaf(S,Node.ID,Size,0); finally FMathLeaf:=OldMathLeaf; FTextStyle.Points:=OldPoints; end;
    if Result.TextRun.Valid then Result.MeasureWidth(Result.TextRun.Width*Result.TextEm);
    if Length(SourceMap)>0 then begin
      { Shape the visible run once, then map its caret stops back to source
        characters. Re-shaping every prefix was quadratic and lost the full
        run's ligatures, kerning and CJK spacing at intermediate stops. }
      RenderedStops:=Result.Stops;
      if Length(RenderedStops)=0 then begin
        SetLength(RenderedStops,UTF8Length(S)+1); P:=1;
        for I:=1 to High(RenderedStops) do begin
          Inc(P,Max(1,UTF8CodepointSize(PChar(S)+P-1)));
          RenderedStops[I]:=TeXTextWidth(FCanvas,Copy(S,1,P-1));
        end;
      end;
      Result.CharCount:=High(SourceMap); SetLength(Result.Stops,Length(SourceMap));
      for I:=0 to High(SourceMap) do Result.Stops[I]:=RenderedStops[Min(SourceMap[I],High(RenderedStops))];
    end;
    if (Node.ID>=0) and IsEmptyMathArgument(Node) and not HideEditingMarks then begin Result.Shape:=3; Result.W:=14; end;
  end
  else
  begin
    Result:=TDraftBox.Create; Above:=0; Below:=0;
    for I:=0 to Node.Children.Count-1 do
    begin
      B:=TextBox(TMathNode(Node.Children[I]),Size); B.X:=Result.W;
      Result.MeasureWidth(Result.NaturalWidth+B.NaturalWidth);
      Above:=Max(Above,B.Baseline); Below:=Max(Below,B.H-B.Baseline); Result.Children.Add(B);
    end;
    Result.Baseline:=Above; Result.H:=Above+Below;
    for I:=0 to Result.Children.Count-1 do begin B:=TDraftBox(Result.Children[I]); B.Y:=Above-B.Baseline; end;
    Result.HasInkMetric:=True;
    for I:=0 to Result.Children.Count-1 do begin
      B:=TDraftBox(Result.Children[I]); Result.InkAbove:=Max(Result.InkAbove,B.Baseline-InkTop(B));
      Result.InkBelow:=Max(Result.InkBelow,InkBottom(B)-B.Baseline);
    end;
  end;
  FDefaultFont:=OldFont; FDefaultStyle:=OldStyle; FDefaultHeight:=OldHeight;
  FTextStyle:=OldTextStyle; FTextStyleDepth:=OldDepth;
end;
function PreviewArgument(Node:TMathNode; MathMode:Boolean; Macros:TMacroRegistry; BindSource:Boolean=True):TMathNode;
var I,ID:Integer; Error,Value:string;
  procedure Number(N:TMathNode);
  var J:Integer;
  begin
    N.ID:=ID; N.PreviewOrigin:=TMathNode(Node.Children[0]);
    for J:=0 to N.Children.Count-1 do Number(TMathNode(N.Children[J]));
  end;
begin
  if BindSource and (Node.Kind=mkOptional) and (Node.Prefix='') and (Node.Children.Count>0) then begin
    Value:=Node.Text; if Value='\NoValue' then Value:='';
    ID:=TMathNode(Node.Children[0]).ID;
    if MathMode then begin
      if not ParseMath(Value,Result,Error,Macros,True,@ParseParagraph) then Result:=TMathNode.Create(mkText,Value);
    end else Result:=ParseParagraph(Value,Macros);
    Number(Result); Exit;
  end;
  if Node is TInfixFraction then begin
    Result:=TInfixFraction.Create(Node.Kind,Node.Text);
    TInfixFraction(Result).Opening:=TInfixFraction(Node).Opening;
    TInfixFraction(Result).Closing:=TInfixFraction(Node).Closing;
    TInfixFraction(Result).Thickness:=TInfixFraction(Node).Thickness;
  end else if Node is TDelimitedArgument then begin
    Result:=TDelimitedArgument.Create(Node.Kind,Node.Text);
    TDelimitedArgument(Result).Number:=TDelimitedArgument(Node).Number;
  end else Result:=TMathNode.Create(Node.Kind,Node.Text);
  Result.ID:=Node.ID; Result.Prefix:=Node.Prefix; Result.Suffix:=Node.Suffix;
  if BindSource then begin
    Result.PreviewOrigin:=Node.PreviewOrigin; if Result.PreviewOrigin=nil then Result.PreviewOrigin:=Node;
  end;
  Result.DefinitionArgument:=Node.DefinitionArgument;
  Result.PreviewFirst:=Node.PreviewFirst; Result.PreviewChars:=Node.PreviewChars;
  Result.PreviewPrefix:=Node.PreviewPrefix; Result.PreviewSuffix:=Node.PreviewSuffix;
  Result.ListMode:=Node.ListMode;
  Result.NativePackage:=Node.NativePackage; Result.LiteralArguments:=Node.LiteralArguments;
  Result.OptionalDefault:=Node.OptionalDefault; Result.Hidden:=Node.Hidden; Result.PreviewAtomic:=Node.PreviewAtomic;
  Result.DiagramField:=Node.DiagramField;
  Result.TextMode:=Node.TextMode; Result.SectionChange:=Node.SectionChange; Result.LayoutChange:=Node.LayoutChange;
  Result.SourceEditing:=Node.SourceEditing; Result.SourceExpanded:=Node.SourceExpanded; Result.SourceCollapsed:=Node.SourceCollapsed;
  if Node.SourcePreview<>nil then Result.SourcePreview:=PreviewArgument(Node.SourcePreview,MathMode,Macros,BindSource);
  for I:=0 to Node.Children.Count-1 do Result.Add(PreviewArgument(TMathNode(Node.Children[I]),MathMode,Macros,BindSource));
end;
{$I nativeboxes.inc}
{$I diagonalbox.inc}
function PreviewMarker(Node:TMathNode; const Command,Prefix:string):Integer;
var S,Start:string;
begin
  Result:=-1;
  if (Node.Kind<>mkCommand) or (Node.Text<>Command) then Exit;
  S:=Node.TeX; Start:=Command+'{'+Prefix;
  if (Length(S)>Length(Start)+1) and (S[Length(S)]='}') and (Copy(S,1,Length(Start))=Start) then
    Result:=StrToIntDef(Copy(S,Length(Start)+1,Length(S)-Length(Start)-1),-1);
end;
function BindLiteralPreviewArgument(Node:TMathNode; const Args:array of TMathNode;
  const Marker:string; MathMode:Boolean; Macros:TMacroRegistry):Boolean;
var I,J:Integer; Token,Value:string; Argument,Field:TMathNode;
begin
  Result:=False;
  if not (Node.Kind in [mkText,mkProse,mkRaw,mkCommand,mkTextCommand]) or (Node.Children.Count<>0) then Exit;
  if Pos('PasTeXDraftArg',Node.Text)=0 then Exit;
  for I:=0 to High(Args) do begin
    if Args[I]=nil then Continue; Token:=Marker+'{PasTeXDraftArg'+IntToStr(I)+'}';
    if Pos(Token,Node.Text)=0 then Continue;
    Argument:=PreviewArgument(Args[I],MathMode,Macros);
    try
      Value:='';
      if Argument.Kind in [mkGroup,mkOptional] then
        for J:=0 to Argument.Children.Count-1 do Value:=Value+TMathNode(Argument.Children[J]).TeX
      else Value:=Argument.TeX;
      Field:=Argument; while Field.Children.Count>0 do Field:=TMathNode(Field.Children[0]);
      Node.ID:=Field.ID; Node.Text:=StringReplace(Node.Text,Token,Value,[rfReplaceAll]);
      Result:=True;
    finally Argument.Free; end;
  end;
end;
function TParagraphDraft.PackageBox(Node:TMathNode; Size:Integer):TDraftBox;
var Info:TMacroInfo; Values,Formatted:TPackageArguments; Args:array[1..9] of TMathNode;
    Tree:TMathNode; Name,Template,Error:string; I,J:Integer; OldMathLeaf:Boolean; Mapping:TPackagePreviewMap;
  procedure ClearIDs(N:TMathNode);
  var K:Integer;
  begin N.ID:=-1; for K:=0 to N.Children.Count-1 do ClearIDs(TMathNode(N.Children[K])); end;
  function Field(N:TMathNode):TMathNode;
  begin Result:=N; while Result.Children.Count>0 do Result:=TMathNode(Result.Children[0]); end;
  procedure BindTokens(N,Original:TMathNode; const Parts:TPackagePreviewParts; SingleByte:Boolean);
  var K,Index,Opening:Integer; Child,Replacement:TMathNode; Raw:string;
  begin
    for K:=0 to N.Children.Count-1 do begin
      Child:=TMathNode(N.Children[K]); Index:=PreviewMarker(Child,'\text','PasTeXNative');
      if (Index>=0) and (Index<Length(Parts)) then begin
        Replacement:=nil;
        if not ParseMath(Parts[Index].Text,Replacement,Error,Macros,True,@ParseParagraph) then Replacement:=TMathNode.Create(mkText,Parts[Index].Text);
        ClearIDs(Replacement); Replacement.ID:=Original.ID;
        Replacement.PreviewChars:=Parts[Index].Count; Replacement.PreviewFirst:=Parts[Index].First;
        if SingleByte then Raw:=Copy(Original.Text,Parts[Index].First+1,Parts[Index].Count)
        else Raw:=UTF8Copy(Original.Text,Parts[Index].First+1,Parts[Index].Count);
        Opening:=Pos('{',Raw);
        if (Opening>0) and ((Copy(Raw,1,1)='\') or (Copy(Raw,1,1)='^')) then begin
          Replacement.PreviewPrefix:=FieldCharOffset(Raw,Opening);
          if Copy(Raw,Length(Raw),1)='}' then Replacement.PreviewSuffix:=1;
        end else if Copy(Raw,1,1)='^' then Replacement.PreviewPrefix:=1
        else Replacement.PreviewAtomic:=Copy(Raw,1,1)='\';
        N.ReplaceChild(K,Replacement);
      end else BindTokens(Child,Original,Parts,SingleByte);
    end;
  end;
  procedure Bind(N:TMathNode);
  var K,Index:Integer; Child,Replacement,Original:TMathNode;
  begin
    N.ID:=-1;
    for K:=0 to N.Children.Count-1 do begin
      Child:=TMathNode(N.Children[K]); Index:=PreviewMarker(Child,'\text','PasTeXDraftArg');
      if (Index>=1) and (Index<=Length(Values)) then begin
        if Values[Index-1]='' then begin
          Replacement:=TMathNode.Create(mkRow); Original:=Field(Args[Index]);
          Replacement.Add(TMathNode.Create(mkText)).ID:=Original.ID;
        end else if Formatted[Index-1]=#0 then Replacement:=PreviewArgument(Args[Index],True,Macros)
        else begin
          Replacement:=nil;
          if not ParseMath(Formatted[Index-1],Replacement,Error,Macros,True,@ParseParagraph) then Replacement:=TMathNode.Create(mkText,Values[Index-1]);
          ClearIDs(Replacement); Original:=Field(Args[Index]); Replacement.ID:=Original.ID;
          if Length(Mapping[Index-1])>0 then begin
            Replacement.ID:=-1;
            BindTokens(Replacement,Original,Mapping[Index-1],Length(Original.Text)=UTF8Length(Original.Text));
          end else Replacement.PreviewChars:=UTF8Length(Original.Text);
        end;
        if Replacement.Kind in [mkGroup,mkOptional] then begin Replacement.Kind:=mkRow; Replacement.Prefix:=''; Replacement.Suffix:=''; end;
        N.ReplaceChild(K,Replacement);
      end else Bind(Child);
    end;
  end;
begin
  Result:=nil; if (Macros=nil) or (Node.Kind<>mkCommand) then Exit;
  Info:=Macros.Find(Copy(Node.Text,2,MaxInt));
  if (Info=nil) or (Info.ArgCount>9) or ((Info.PreviewAdapter<>'units') and (Info.PreviewAdapter<>'derivative')) then Exit;
  FillChar(Args,SizeOf(Args),0); SetLength(Values,Info.ArgCount); J:=0; Name:=Copy(Node.Text,2,MaxInt);
  if Info.PreviewName<>'' then begin Name:=Info.PreviewName; if Pos('*',Node.Text)>0 then Name:=Name+'*'; end;
  for I:=0 to Node.Children.Count-1 do begin
    Tree:=TMathNode(Node.Children[I]);
    if Tree.Kind=mkRaw then begin Name:=Name+Trim(Tree.Text); Continue; end;
    if J>=Length(Values) then Break; Args[J+1]:=Tree;
    if (Tree.Kind=mkOptional) and (Tree.Prefix='') then Values[J]:=Tree.Text
    else begin
      Template:=Tree.TeX;
      Values[J]:=Copy(Template,Length(Tree.Prefix)+1,Length(Template)-Length(Tree.Prefix)-Length(Tree.Suffix));
    end;
    Inc(J);
  end;
  if J<>Length(Values) then Exit;
  if not PackageMathPreview(Name,Values,HeadingContext,Template,Formatted,@Mapping,FDisplayMath) then Exit;
  Tree:=nil; if not ParseMath(Template,Tree,Error,Macros,True,@ParseParagraph) then Exit;
  OldMathLeaf:=FMathLeaf; FMathLeaf:=True;
  try
    Bind(Tree); Result:=MathBox(Tree,Size); Result.ID:=Node.ID;
    Result.SetAtomicStops(UTF8Length(Node.Text));
  finally FMathLeaf:=OldMathLeaf; Tree.Free; end;
end;
{ An alignment reads its column specification, & and \\ before laying out
  cells. Expand those tokens first and retain offsets into each argument. }
function ExpandTable(const Template:string; Command:TMathNode; const Args:array of TMathNode;
  Macros:TMacroRegistry):TMathNode;
const Marker='\label{PasTeXDraftArg';
var Fields:array of record First,After:Integer; Node:TMathNode; end;
    Buffer:TAnsiStringBuilder; Count,Index,P,Q,I,Offset:Integer; Arg:TMathNode;
  procedure Emit(N:TMathNode; Strip:Boolean=False);
  var K:Integer;
  begin
    if not Strip then Buffer.Append(N.Prefix);
    if (N.Kind in MathTextKinds) and (N.Text<>'') then begin
      if Count=Length(Fields) then SetLength(Fields,Count*2+16);
      Fields[Count].First:=Buffer.Length; Fields[Count].Node:=N;
      Buffer.Append(N.Text); Fields[Count].After:=Buffer.Length; Inc(Count);
    end;
    for K:=0 to N.Children.Count-1 do Emit(TMathNode(N.Children[K]));
    if not Strip then Buffer.Append(N.Suffix);
  end;
  procedure Bind(N:TMathNode);
  var K:Integer; Origin:TMathNode;
  begin
    N.ID:=Command.ID; Inc(Offset,Length(N.Prefix));
    if N.Kind in [mkTable,mkEnvironment] then N.PreviewOrigin:=Command;
    if N.Kind in MathTextKinds then begin
      while (Index<Count) and (Fields[Index].After<=Offset) do Inc(Index);
      if (Index<Count) and (Fields[Index].First<=Offset) then begin
        Origin:=Fields[Index].Node; N.ID:=Origin.ID; N.PreviewOrigin:=Origin;
        if Origin.PreviewOrigin<>nil then N.PreviewOrigin:=Origin.PreviewOrigin;
        N.PreviewFirst:=Origin.PreviewFirst+FieldCharOffset(Origin.Text,Offset-Fields[Index].First);
      end;
      Inc(Offset,Length(N.Text));
    end;
    for K:=0 to N.Children.Count-1 do Bind(TMathNode(N.Children[K]));
    Inc(Offset,Length(N.Suffix));
  end;
begin
  Result:=nil; Count:=0; P:=1; Buffer:=TAnsiStringBuilder.Create(Length(Template));
  try
    repeat
      Q:=Pos(Marker,Template,P); if Q=0 then Break;
      Buffer.Append(Copy(Template,P,Q-P)); P:=Q+Length(Marker);
      if (P>=Length(Template)) or not (Template[P] in ['0'..'9']) or (Template[P+1]<>'}') then Exit;
      I:=Ord(Template[P])-Ord('0'); Inc(P,2);
      if (I>High(Args)) or (Args[I]=nil) then Exit;
      Arg:=Args[I]; if Buffer.Length+MathSourceLength(Arg)>65536 then Exit;
      if (Arg.Kind=mkOptional) and (Arg.Prefix='') then Buffer.Append(Arg.Text)
      else Emit(Arg,Arg.Kind in [mkGroup,mkOptional]);
    until False;
    Buffer.Append(Copy(Template,P,MaxInt)); if Buffer.Length>65536 then Exit;
    Result:=ParseParagraph(Buffer.ToString,Macros);
    Index:=0; Offset:=0;
    try Bind(Result); except Result.Free; raise; end;
  finally Buffer.Free; end;
end;
function TParagraphDraft.ExpandCommand(Node:TMathNode; MathMode:Boolean):TMathNode;
var Info:TMacroInfo; Name,Template,Modifier,Expanded,Marker,DefaultValue,Error:string;
    I,J,K:Integer; Arg:TMathNode; Args:array[0..9] of TMathNode; Values,Actual:TTeXArgumentValues;
    Tests:PTeXArgumentValues; Param:TDocumentParameter; Env:TEnvironmentMacro;
  procedure Bind(N:TMathNode);
  var K,Index:Integer; Child,Replacement:TMathNode;
  begin
    if MathMode then N.ID:=-1 else N.ID:=Node.ID;
    if N.Kind=mkEnvironment then begin
      N.PreviewOrigin:=Node.PreviewOrigin; if N.PreviewOrigin=nil then N.PreviewOrigin:=Node;
    end;
    for K:=0 to N.Children.Count-1 do begin
      Child:=TMathNode(N.Children[K]);
      Index:=PreviewMarker(Child,Marker,'PasTeXDraftArg');
      { A list needs its items as direct children of the body row. }
      if (Env<>nil) and (Child.Kind=mkRow) and (Child.Children.Count in [1,2]) and
         ((Child.Children.Count=1) or (TMathNode(Child.Children.Last).TeX='')) then begin
        Index:=PreviewMarker(TMathNode(Child.Children[0]),Marker,'PasTeXDraftArg');
        if (Index>=0) and (Index<=Info.ArgCount) and
           ((Args[Index]=nil) or (Args[Index].Kind<>mkRow)) then Index:=-1;
      end;
      if (Index>=0) and (Index<=Info.ArgCount) and (Args[Index]<>nil) then begin
        Replacement:=PreviewArgument(Args[Index],MathMode,Macros);
        if Replacement.Kind in [mkGroup,mkOptional] then begin
          Replacement.Kind:=mkRow; Replacement.Prefix:=''; Replacement.Suffix:='';
        end;
        N.ReplaceChild(K,Replacement);
      end else if not BindLiteralPreviewArgument(Child,Args,Marker,MathMode,Macros) then Bind(Child);
    end;
  end;
begin
  Result:=nil;
  { Bound generated commands separately for each explicit invocation. }
  if (FExpansionDepth=0) or (FExpansionLimit=nil) then begin
    FExpansionBudget:=256; FExpansionLimit:=@FExpansionBudget;
  end;
  if (Macros=nil) or (FExpansionDepth>=16) or (FExpansionLimit^<=0) then Exit;
  Env:=nil;
  if (Node.Kind=mkEnvironment) and not MathMode then begin
    Name:=Node.Text; Env:=Macros.FindEnvironment(Name);
    if (Env=nil) or (Node.Children.Count<>Env.HeaderCount+1) then Exit;
    Info:=Env;
  end else if Node.Kind=mkCommand then begin
    Name:=Copy(Node.Text,2,MaxInt); Info:=Macros.Find(Name);
    if Info is TEnvironmentMacro then Exit;
  end else Exit;
  if (Info=nil) or not Info.Expandable or Info.Undefined or (Info.ArgCount>9) or (Info.GlyphFont<>'') or
     (Info.PreviewAdapter='units') or (Info.PreviewAdapter='derivative') or
     (Info.PreviewAdapter='box') or (Info.PreviewAdapter='adjustbox') or
     (Info.PreviewAdapter='colorbox') or (Info.PreviewAdapter='space') then Exit;
  if MathMode and (((Info.PackageSource<>'') and (MathArgumentCount(Name)>=0)) or
     ((Name='reallywidehat') and (Pos('\mathpalette\PasTeXWideHat',Info.Body)>0))) then Exit;
  if not RefreshArgumentDefaults(Node,Info) then Exit;
  J:=0; Modifier:='';
  if (Info is TDelimiterMacro) and (Node.Children.Count>0) then begin
    Arg:=TMathNode(Node.Children[0]);
    if (Arg.Kind=mkRaw) and Arg.Hidden then begin Modifier:=Arg.Text; Inc(J); end;
  end;
  Dec(FExpansionLimit^); FillChar(Args,SizeOf(Args),0);
  Template:=Macros.ReplacementBody(Info,Modifier);
  if Env<>nil then begin
    { The body follows the opening code unless the signature captures it. }
    if not Env.CapturesBody then begin
      Args[0]:=TMathNode(Node.Children[Env.HeaderCount]);
      Template:=Template+'\label{PasTeXDraftArg0}';
    end;
    Template:=Template+Env.Closing;
  end;
  if MathMode then Marker:='\text'
  else begin
    Marker:='\label';
    Template:=PackageTextTemplate(Info.PreviewAdapter,Info.PreviewName,Template,HeadingContext);
  end;
  { A conditional reads the original tokens. Only its selected branch
    receives markers that point back to editable argument fields. }
  Tests:=nil;
  if (Pos('\if',Template)>0) or (Pos('\If',Template)>0) or (Pos('\@if',Template)>0) or
     (Pos('\not',Template)>0) then Tests:=@Actual;
  for K:=1 to Info.ArgCount do begin
    Arg:=nil; if J<Node.Children.Count then Arg:=TMathNode(Node.Children[J]);
    I:=ArgumentNumber(Arg,K);
    Param:=Info.Parameter(I);
    if (Arg<>nil) and (Arg.Kind=mkOptional) and Arg.OptionalDefault then DefaultValue:=Arg.Text
    else DefaultValue:=ParameterDefault(Param);
    if (Param.Kind in OptionalParameters) and
       ((Arg=nil) or (Arg.Kind<>mkOptional) or ((Arg.Prefix='') and (Arg.Children.Count=0))) then begin
      Values[I]:=DefaultValue; Actual[I]:=DefaultValue;
      if (Arg<>nil) and (Arg.Kind=mkOptional) then Inc(J);
      Continue;
    end;
    if Arg=nil then Exit;
    Args[I]:=Arg; Inc(J);
    if Param.Kind in FlagParameters then begin
      if Arg.Text='' then Values[I]:='\BooleanFalse' else Values[I]:='\BooleanTrue';
      Actual[I]:=Values[I]; Continue;
    end;
    if Tests<>nil then begin
      if (Arg.Kind=mkOptional) and (Arg.Prefix='') then Actual[I]:=DefaultValue
      else Actual[I]:=ArgumentContent(Arg);
    end;
    if MathMode and (Info.PreviewAdapter='mathpalette') and (I=1) then
      Values[I]:=ArgumentContent(Arg)
    else Values[I]:=Marker+'{PasTeXDraftArg'+IntToStr(I)+'}';
  end;
  if not SubstituteTeXParameters(Template,Slice(Values,Info.ArgCount),Expanded,65536,Tests) then Exit;
  if not MathMode and (Pos('\begin',Expanded)>0) and (Pos('PasTeXDraftArg',Expanded)>0) and
     ((Pos('tabular',Expanded)>0) or (Pos('longtable',Expanded)>0)) then
    Exit(ExpandTable(Expanded,Node,Args,Macros));
  if not MathMode then Result:=ReparseParagraph(Expanded,'',Macros,nil,Node.ListMode)
  else if (FExpansionDepth=0) and (Length(Expanded)<=4096) and (Pos('\if',Expanded)=0) then begin
    { Repeated calls share one unbound parse tree during this layout pass.
      Each copy receives its own editable argument IDs. }
    if (FExpansionTemplate=nil) or (FExpansionSource<>Expanded) or (FExpansionRevision<>Macros.Revision) or
       (FExpansionTemplate.ListMode<>Node.ListMode) then begin
      FreeAndNil(FExpansionTemplate); FExpansionSource:=Expanded; FExpansionRevision:=Macros.Revision;
      if not ParseMath(Expanded,FExpansionTemplate,Error,Macros,True,@ParseParagraph,nil,Node.ListMode=cmDisplayMath) then Exit;
      FExpansionTemplate.ListMode:=Node.ListMode;
    end;
    Result:=PreviewArgument(FExpansionTemplate,True,Macros,False);
  end else if not ParseMath(Expanded,Result,Error,Macros,True,@ParseParagraph,nil,Node.ListMode=cmDisplayMath) then Exit;
  try Bind(Result); except FreeAndNil(Result); raise; end;
end;
function TParagraphDraft.ExpandedMacro(Node:TMathNode; Size:Integer):TDraftBox;
var Tree:TMathNode;
begin
  Result:=nil; Tree:=ExpandCommand(Node,True); if Tree=nil then Exit;
  Inc(FExpansionDepth);
  try
    Result:=MathBox(Tree,Size); Result.ID:=Node.ID;
    Result.SetAtomicStops(UTF8Length(Node.Text));
  finally Dec(FExpansionDepth); Tree.Free; end;
end;
function StyledMath(const Text,Style:string):string;
var I,Code:Integer; C:Char;
begin
  Result:='';
  for I:=1 to Length(Text) do
  begin
    C:=Text[I]; Code:=0;
    if C in ['A'..'Z'] then
    begin
      if Style='' then Code:=$1D434+Ord(C)-65;
      if (Style='\mathcal') or (Style='\mathscr') then Code:=$1D49C+Ord(C)-65
      else if Style='\mathbb' then Code:=$1D538+Ord(C)-65
      else if Style='\mathfrak' then Code:=$1D504+Ord(C)-65;
      if Style='\mathbb' then case C of 'C':Code:=$2102; 'H':Code:=$210D; 'N':Code:=$2115; 'P':Code:=$2119; 'Q':Code:=$211A; 'R':Code:=$211D; 'Z':Code:=$2124; end;
      if (Style='\mathcal') or (Style='\mathscr') then case C of 'B':Code:=$212C; 'E':Code:=$2130; 'F':Code:=$2131; 'H':Code:=$210B; 'I':Code:=$2110; 'L':Code:=$2112; 'M':Code:=$2133; 'R':Code:=$211B; end;
      if Style='\mathfrak' then case C of 'C':Code:=$212D; 'H':Code:=$210C; 'I':Code:=$2111; 'R':Code:=$211C; 'Z':Code:=$2128; end;
    end
    else if C in ['a'..'z'] then
    begin
      if Style='' then begin Code:=$1D44E+Ord(C)-97; if C='h' then Code:=$210E; end;
      if Style='\mathfrak' then Code:=$1D51E+Ord(C)-97
      else if Style='\mathbb' then Code:=$1D552+Ord(C)-97;
    end
    else if (C in ['0'..'9']) and (Style='\mathbb') then Code:=$1D7D8+Ord(C)-48;
    if Code=0 then Result:=Result+C else Result:=Result+UnicodeToUTF8(Code);
  end;
end;
function SingleMathAtom(Node:TMathNode):string;
begin
  while Node.Children.Count=1 do Node:=TMathNode(Node.Children[0]);
  if Node.Children.Count=0 then Result:=Node.Text else Result:='';
end;
function TParagraphDraft.ModularBox(Node:TMathNode; Size:Integer; const Command:string):TDraftBox;
var I,Padding:Integer; B:TDraftBox; Em:Double;
  procedure Append(Box:TDraftBox);
  begin
    Box.X:=Result.W; Inc(Result.W,Box.W);
    Result.Baseline:=Max(Result.Baseline,Box.Baseline); Result.Children.Add(Box);
  end;
  procedure Token(const Text:string; OperatorText:Boolean=False);
  var N:TMathNode;
  begin
    if OperatorText then begin
      N:=TMathNode.Create(mkCommand,'\operatorname');
      N.Add(TMathNode.Create(mkText,Text)).ID:=-1;
    end else N:=TMathNode.Create(mkText,Text);
    N.ID:=-1;
    try Append(MathBox(N,Size)); finally N.Free; end;
  end;
begin
  { amsmath.sty's mod family uses fixed mu kerns and ordinary, upright
    operator letters; parentheses remain text-sized even around fractions. }
  Result:=TDraftBox.Create; Result.ID:=Node.ID; Result.Size:=Size;
  Result.Color:=FDefaultColor; Em:=MeasureEm(Size)/18;
  try
    if Command='\bmod' then begin
      Padding:=1; if FMathSize.Level>0 then Padding:=5;
      Result.W:=Round(Padding*Em); Token('mod',True); Inc(Result.W,Round(Padding*Em));
    end else begin
      Padding:=18;
      if not FDisplayMath then begin Padding:=8; if Command='\mod' then Padding:=12; end;
      Result.W:=Round(Padding*Em);
      if Command<>'\mod' then Token('(');
      if Command<>'\pod' then begin Token('mod',True); Inc(Result.W,Round(6*Em)); end;
      if Node.Children.Count>0 then Append(MathBox(TMathNode(Node.Children[0]),Size));
      if Command<>'\mod' then Token(')');
    end;
    for I:=0 to Result.Children.Count-1 do begin
      B:=TDraftBox(Result.Children[I]); B.Y:=Result.Baseline-B.Baseline;
      Result.H:=Max(Result.H,B.Y+B.H);
    end;
    Result.SetAtomicStops(UTF8Length(Node.Text));
  except Result.Free; raise; end;
end;
function ShowCodeSpaces(const Prefix:string):Boolean;
var P:Integer; Options,Key,Value:string;
begin
  P:=1; ReadTeXCommand(Prefix,P); SkipTeXSpace(Prefix,P);
  Result:=Copy(Prefix,P,1)='*';
  if Result then Inc(P);
  Options:=ReadTeXGroup(Prefix,P,'[',']'); P:=1;
  while P<=Length(Options) do begin
    SplitTeXOption(NextTeXListItem(Options,P),Key,Value);
    if Key='showspaces' then Result:=Value<>'false';
  end;
end;
function TParagraphDraft.InlineCodeBox(Node:TMathNode; Size:Integer):TDraftBox;
var TextStyle:TTeXTextStyle; Font:string; Style:TFontStyles; OldHeight,I,Space:Integer; InMath:Boolean;
    Child:TMathNode;
begin
  Child:=TMathNode(Node.Children[0]); TextStyle:=FTextStyle; InMath:=FMathLeaf;
  Font:=FDefaultFont; Style:=FDefaultStyle; OldHeight:=FDefaultHeight;
  FTextStyle.Family:=FTextStyle.Mono; FTextStyle.Series:='m'; FTextStyle.Shape:='n';
  FDefaultFont:='Latin Modern Mono'; FDefaultStyle:=[]; FDefaultHeight:=0; FMathLeaf:=False;
  try Result:=Leaf(Child.Text,Child.ID,Size,0);
  finally
    FDefaultFont:=Font; FDefaultStyle:=Style; FDefaultHeight:=OldHeight;
    FTextStyle:=TextStyle; FMathLeaf:=InMath;
  end;
  Result.NoHyphenation:=True;
  if (Pos(' ',Child.Text)=0) or not ShowCodeSpaces(Node.Prefix) then Exit;
  { Visible spaces keep the advance and the caret stops of the original space. }
  if not Result.TextRun.Valid then begin
    Result.GlyphText:=StringReplace(Child.Text,' ','␣',[rfReplaceAll]); Exit;
  end;
  Space:=-1;
  if Result.TextOutlineFont<>'' then Space:=ChooseTeXGlyph('unicode-'+Result.TextOutlineFont+'-9251');
  if Space<0 then Space:=ChooseTeXGlyph('text-cmtt10-32');
  if Space<0 then Exit;
  for I:=0 to High(Result.TextRun.Glyphs) do with Result.TextRun.Glyphs[I] do
    if (Code=32) and (Outline=0) then begin Outline:=Space+1; RetainTeXGlyph(Space); end;
end;
function TParagraphDraft.MathBox(Node:TMathNode; Size:Integer):TDraftBox;
var State:TBeamerNodeState; OldColor:TColor;
begin
  if (Node.Children.Count=0) and (BeamerNodeRole(Node)<>'') then Exit(TDraftBox.Create);
  State:=Default(TBeamerNodeState); if FBeamerProjection<>nil then State:=FBeamerProjection.State(Node);
  if State.Visibility=bvAbsent then Exit(TDraftBox.Create);
  OldColor:=FDefaultColor;
  if State.Alert then FDefaultColor:=PresentationTheme.Color('alerted text')
  else if BeamerNodeRole(Node)='structure' then FDefaultColor:=PresentationTheme.Color('structure');
  try Result:=MathBoxContent(Node,Size); finally FDefaultColor:=OldColor; end;
  Result.Covered:=State.Visibility=bvCovered;
end;
function TParagraphDraft.HorizontalSpaceBox(Node:TMathNode; Size:Integer; const Space:THorizontalSpace; InMath:Boolean):TDraftBox;
var Em,Quad,Ex,Points,MathEm:Double; Font:TTeXFontMetric;
  function Pixels(const Dimension:TSpaceDimension):Double;
  begin Result:=SpacePixels(Dimension,Em,MathEm,Points,Quad,Ex); end;
begin
  Result:=Leaf('',Node.ID,Size,0); Result.Shape:=7;
  { TeX measures em and ex in the surrounding text font, including in
    scripts. Only mu glue scales with the current math symbol font. }
  Points:=FTextStyle.Points; if Points<=0 then Points:=MathFontPoints(0);
  Em:=FPointPixels*Points;
  Quad:=1; Ex:=0.430556;
  if Result.TextFont<>'' then begin
    Font:=TeXFontMetric(Result.TextFont);
    if Length(Font.Parameters)>4 then Ex:=Font.Parameters[4];
    if (FTextStyle.Encoding<>'TU') and (Length(Font.Parameters)>5) then Quad:=Font.Parameters[5];
  end;
  if InMath then MathEm:=MathQuad(Size) else MathEm:=Em*Quad;
  Result.MeasureWidth(Pixels(Space.Width)); Result.HasInkMetric:=True;
  Result.GlueStretch:=Pixels(Space.Stretch); Result.GlueShrink:=Pixels(Space.Shrink);
  Result.StretchOrder:=Space.Stretch.Order; Result.ShrinkOrder:=Space.Shrink.Order;
  Result.Leader:=Space.Leader;
  Result.InterCharacterGlue:=Space.Kind in [skGlue,skProtected]; Result.KeepGlue:=Space.Kind=skProtected;
  Result.CharCount:=UTF8Length(Node.Text);
end;
function TParagraphDraft.MathBoxContent(Node:TMathNode; Size:Integer):TDraftBox;
var Grid:TMathGridKind; I,Above,Below,OldHeight,Index,OldLevel,ChildLevel,OldDepth:Integer;
    Em,IH,IDep,Clearance,RuleThickness,OldPoints,SpaceWidth,RadHeight,RadDepth:Double;
    B,A,Stack:TDraftBox; S,PlainText,OldFont,Ch,SavedMathStyle:string; Formula:TMathNode;
    OldStyle:TFontStyles; OldDisplay:Boolean; P:Integer;
    Info:TMacroInfo; OuterMacros,LocalMacros:TMacroRegistry; Command:string;
    OldTextStyle:TTeXTextStyle; Space:THorizontalSpace; VisibleStops:TCharStops; Radical:TTeXCharMetric;
begin
  if Node.Hidden and (Node.Kind=mkRaw) then Exit(TDraftBox.Create);
  if HideEditingMarks and (Node.Kind=mkComment) then Exit(TDraftBox.Create);
  if InlineLiteralGroup(Node) and (Node.Children.Count=1) then Exit(InlineCodeBox(Node,Size));
  if Node.PreviewChars>=0 then begin
    I:=Node.PreviewChars; Node.PreviewChars:=-1;
    try Result:=MathBox(Node,Size); finally Node.PreviewChars:=I; end;
    if Node.TeX='' then begin Result.Children.Clear; Result.Text:=''; Result.Shape:=0; Result.W:=0; end;
    Result.ID:=Node.ID; Result.FirstChar:=Node.PreviewFirst; Result.CharCount:=I; SetLength(Result.Stops,I+1);
    Result.SourceMapped:=True; Result.Size:=Size;
    for P:=0 to I do
      if Node.PreviewAtomic and (P<I) then Result.Stops[P]:=0
      else Result.Stops[P]:=Round(Result.W*EnsureRange(P-Node.PreviewPrefix,0,
        Max(0,I-Node.PreviewPrefix-Node.PreviewSuffix))/Max(1,I-Node.PreviewPrefix-Node.PreviewSuffix)); Exit;
  end;
  if (Node.Kind=mkText) and (Node.Children.Count=0) and (Trim(Node.Text)<>'') then begin
    Result:=MathTextBox(Node,Size); if Result<>nil then Exit;
  end;
  OuterMacros:=Macros; LocalMacros:=nil;
  if (Node.Kind in [mkGroup,mkEnvironment]) and HasMacroDefinitions(Node) and (Macros<>nil) then begin
    LocalMacros:=Macros.Clone; Macros:=LocalMacros; FMacroScopes.Add(Macros);
  end;
  try
  if Node.TextMode then Exit(TextBox(Node,Size));
  if Node.Kind=mkDiagram then Exit(DiagramBox(Node,Size,FMathWidth));
  if Node.Kind=mkFormula then Exit(FormulaBox(Node,Size));
  if Node.Kind in [mkDefinition,mkUnknownCommand,mkComment] then begin
    Result:=DefinitionBox(Node,Size,FMathWidth);
    if (Node.Kind=mkDefinition) and (Macros<>nil) then Macros.ApplyDefinition(Node.TeX,FMacroScopes);
    Exit;
  end;
  Formula:=MathChoiceArgument(Node,FMathSize.Level,FDisplayMath);
  if Formula<>nil then begin Result:=MathBox(Formula,Size); Result.ID:=Node.ID; Exit; end;
  S:=Node.Text;
  if (Node.Kind=mkRaw) and (Copy(S,1,1)='\') then begin
    P:=1; Command:=ReadTeXCommand(S,P); Em:=0;
    case Command of
      'big','bigl','bigr','bigm':Em:=1.2;
      'Big','Bigl','Bigr','Bigm':Em:=1.8;
      'bigg','biggl','biggr','biggm':Em:=2.4;
      'Bigg','Biggl','Biggr','Biggm':Em:=3.0;
      'middle','right':Em:=1;
    end;
    if Em>0 then begin
      Result:=SingleDelimiter(Node,Trim(Copy(S,P,MaxInt)),Size,Em);
      if Result<>nil then Exit;
    end;
  end;
  Info:=nil; if (Macros<>nil) and (Node.Kind=mkCommand) then Info:=Macros.Find(Copy(Node.Text,2,MaxInt));
  Command:=Node.Text; if (Info<>nil) and (Info.NativeName<>'') then Command:=Info.NativeName;
  if (Node.Kind=mkCommand) and ((Command='\bmod') or (Command='\mod') or
     (Command='\pmod') or (Command='\pod')) and
     ((Info=nil) or (Info.PackageSource<>'') or (Info.NativeName<>'') or
      ((Info.Body='') and not Info.Expandable and not Info.Undefined)) then
    Exit(ModularBox(Node,Size,Command));
  if (Node.Kind=mkCommand) and (Node.Children.Count=2) and
     ((Command='\overset') or (Command='\underset') or (Command='\stackrel')) and
     ((Info=nil) or (Info.PackageSource<>'') or (Info.Body='') or (Info.NativeName<>'')) then begin
    { amsmath uses mathop with explicit limits. TeX make_op supplies the
      extension font's clearances, baseline distances and outer padding. }
    A:=MathBox(TMathNode(Node.Children[1]),Size);
    B:=ScriptBox(TMathNode(Node.Children[0]));
    Result:=TDraftBox.Create; Result.Color:=FDefaultColor; Result.ID:=Node.ID; Result.Size:=Size;
    Result.W:=Max(A.W,B.W); A.X:=(Result.W-A.W) div 2; B.X:=(Result.W-B.W) div 2;
    if Command='\underset' then begin
      B.Y:=A.H+Round(Max(ExtensionParameter(10,0.166667),ExtensionParameter(12,0.6)-B.Baseline));
      Result.H:=B.Y+B.H+Round(ExtensionParameter(13,0.1)); Result.Baseline:=A.Baseline;
    end else begin
      B.Y:=-B.H-Round(Max(ExtensionParameter(9,0.111111),ExtensionParameter(11,0.2)-Max(0,B.H-B.Baseline)));
      A.Y:=-B.Y+Round(ExtensionParameter(13,0.1)); Inc(B.Y,A.Y);
      Result.H:=A.Y+A.H; Result.Baseline:=A.Y+A.Baseline;
    end;
    Result.Children.Add(A); Result.Children.Add(B);
    Result.HasInkMetric:=True; Result.InkAbove:=Result.Baseline; Result.InkBelow:=Result.H-Result.Baseline;
    Exit;
  end;
  if (Node.Kind=mkCommand) and (Command='\boxed') and (Node.Children.Count>0) and
     ((Info=nil) or (Info.PackageSource<>'') or (Info.Body='') or (Info.NativeName<>'')) then begin
    OldDisplay:=FDisplayMath; OldLevel:=FMathSize.Level; FDisplayMath:=True; FMathSize.Level:=0;
    try A:=MathBox(TMathNode(Node.Children[0]),MathFontSize(0));
    finally FDisplayMath:=OldDisplay; FMathSize.Level:=OldLevel; end;
    { amsmath boxed uses fbox with display style and the ordinary 3pt inset. }
    P:=Max(1,Round(3.4*FEmFactor));
    Result:=TDraftBox.Create; Result.Color:=FDefaultColor; Result.Shape:=15; Result.ID:=Node.ID; Result.Size:=Size;
    Result.Art.AccentHeight:=Max(1,Round(0.4*FEmFactor)); Result.Color:=FDefaultColor;
    A.X:=P; A.Y:=P; Result.Children.Add(A);
    Result.W:=A.W+2*P; Result.H:=A.H+2*P; Result.Baseline:=A.Baseline+P;
    Result.HasInkMetric:=True; Result.InkAbove:=Result.Baseline; Result.InkBelow:=Result.H-Result.Baseline;
    Exit;
  end;
  if (Node.Kind=mkCommand) and IsNamedMathOperator(Command) and
     ((Info=nil) or (Info.PackageSource<>'') or (Info.Body='') or (Info.NativeName<>'')) then begin
    { amsopn qopname selects symoperators, independently of surrounding
      NFSS text declarations and of the previous paragraph's PDF anchors. }
    OldTextStyle:=FTextStyle; OldDepth:=FTextStyleDepth;
    OldFont:=FDefaultFont; OldStyle:=FDefaultStyle; OldHeight:=FDefaultHeight;
    UseOperatorFont;
    Formula:=TMathNode.Create(mkText,SymbolDisplay(Copy(Command,2,MaxInt)));
    Formula.ID:=-1;
    try Result:=TextBox(Formula,Size);
    finally
      Formula.Free; FTextStyle:=OldTextStyle; FTextStyleDepth:=OldDepth;
      FDefaultFont:=OldFont; FDefaultStyle:=OldStyle; FDefaultHeight:=OldHeight;
    end;
    if Result.TextRun.Valid then Result.MeasureWidth(Result.TextRun.Width*Result.TextEm);
    Result.ID:=Node.ID; Result.SetAtomicStops(UTF8Length(Node.Text));
    Exit;
  end;
  if (Node.Kind in [mkCommand,mkTextCommand]) and
     ((Command='\{') or (Command='\}') or (Command='\lbrace') or (Command='\rbrace')) and
     ((Info=nil) or (Info.PackageSource<>'')) then begin
    { fontmath.ltx declares math braces in the upright symbols family.
      Text-mode braces still go through TextSymbolBox and NFSS. }
    S:='lbrace'; if (Command='\}') or (Command='\rbrace') then S:='rbrace';
    Index:=ChooseTeXGlyph('math-symbol-'+IntToStr(MathFontPoints(FMathSize.Level))+'-'+S);
    if Index>=0 then begin
      Result:=MathGlyphBox(Index,Node.ID,Size,UTF8Length(Node.Text));
      Result.Text:='{'; if S='rbrace' then Result.Text:='}'; Exit;
    end;
  end;
  if (Node.Kind in [mkCommand,mkTextCommand]) and ((Info=nil) or (Info.PackageSource<>'')) then begin
    OldPoints:=FTextStyle.Points; FTextStyle.Points:=FMathSize.Requested[FMathSize.Level];
    try Result:=TextSymbolBox(Node,Size); finally FTextStyle.Points:=OldPoints; end;
    if Result<>nil then Exit;
  end;
  if (Node.Kind=mkCommand) and ((Info=nil) or (Info.GlyphFont='')) and (TeXLargeOperator(Command) or (Command='\iint') or
    (Command='\iiint') or (Command='\iiiint')) and ((Info=nil) or (Info.PackageSource<>'') or (Info.NativeName<>'')) then begin
    S:=Copy(Command,2,MaxInt); if FDisplayMath then S:=S+'-display' else S:=S+'-text';
    Index:=ChooseTeXGlyph(S,0,@FMathSize);
    if Index>=0 then begin
      Result:=MathGlyphBox(Index,Node.ID,Size,UTF8Length(Node.Text),True);
      Result.Text:=SymbolDisplay(Copy(Node.Text,2,MaxInt)); Exit;
    end;
  end;
  Result:=PackageGlyphBox(Node,Size,True); if Result<>nil then Exit;
  if (Info<>nil) and (ExtractFileName(Info.PackageSource)='stmaryrd.sty') then
    case Command of
      '\llbracket','\rrbracket','\llfloor','\rrfloor','\llceil','\rrceil':
        Exit(SingleDelimiter(Node,Command,Size,1));
      '\interleave','\biginterleave':begin
        Result:=TDraftBox.Create; Result.ID:=Node.ID; Result.Size:=Size; Result.Shape:=9;
        Result.Color:=FDefaultColor; Em:=MeasureEm(Size);
        Result.H:=Round(Em); Result.TextEm:=0.04*Em;
        if (Command='\biginterleave') and FDisplayMath then Result.H:=Round(Em*1.45);
        Result.W:=Max(8,Round(Result.H*0.7)); Result.Baseline:=Round(Result.H/2+0.25*Em);
        for I:=1 to 3 do DraftLine(Result,I*Result.W/4,0,I*Result.W/4,Result.H);
        Result.SetAtomicStops(UTF8Length(Node.Text)); Exit;
      end;
    end;
  if (Node.Kind=mkCommand) and (Node.Children.Count=1) and
     ((S='\ensuremath') or (S='\shoveleft') or (S='\shoveright') or (S='\mathord') or (S='\mathop') or (S='\mathbin') or (S='\mathrel') or
      (S='\mathopen') or (S='\mathclose') or (S='\mathpunct') or (S='\mathinner')) then begin
    if (Node.ID<0) and (S='\mathopen') and (TMathNode(Node.Children[0]).TeX='{}') then Exit(TDraftBox.Create);
    Result:=MathBox(TMathNode(Node.Children[0]),Size); Result.ID:=Node.ID; Exit;
  end;
  if (Node.Kind in [mkCommand,mkTextCommand]) and
     ReadHorizontalSpace(Node.TeX,Space,TeXEngine,RegistryLengths(Macros),FDisplayMath or IsMathField(Node)) then
    Exit(HorizontalSpaceBox(Node,Size,Space,FDisplayMath or IsMathField(Node)));
  Result:=NativeBox(Node,Size,nbMath); if Result<>nil then Exit;
  Result:=ExpandedMacro(Node,Size); if Result<>nil then Exit;
  Result:=PackageBox(Node,Size); if Result<>nil then Exit;
  if Node.Text='\label' then begin
    if HideEditingMarks then Exit(TDraftBox.Create);
    Exit(LabelBox(Node,Max(7,Round(Size*0.8))));
  end;
  if (Node.Text='\tag') or (Node.Text='\tag*') or
     (Node.Text='\notag') or (Node.Text='\nonumber') then Exit(TDraftBox.Create);
  if Node.Kind=mkCommand then begin Result:=LogoBox(Node,Size); if Result<>nil then Exit; end;
  if (Node.Kind=mkCommand) and ((Copy(Node.Text,1,5)='\text') or (Node.Text='\emph') or
     (Node.Text='\operatorname') or (Node.Text='\operatorname*')) then Exit(TextBox(Node,Size));
  P:=1; Ch:=ReadTeXCommand(Node.Text,P);
  if (Node.Kind=mkTextCommand) and IsLabelReference(Ch) then
  begin
    S:=ReadReferenceKeys(Node.Text,Ch,P);
    if Context<>nil then S:=Context.ReferenceText(S,Ch) else S:='??';
    Result:=Leaf(S,Node.ID,Size,0); Result.CharCount:=UTF8Length(Node.Text); Exit;
  end;
  if (Node.Kind=mkCommand) and ((Pos('\math',Node.Text)=1) or (Node.Text='\bm') or (Node.Text='\boldsymbol')) and (Node.Children.Count>0) then
  begin
    SavedMathStyle:=FMathStyle; FMathStyle:=Node.Text;
    try
      A:=MathBox(TMathNode(Node.Children[0]),Size);
      Result:=TDraftBox.Create; Result.Color:=FDefaultColor; Result.ID:=Node.ID; Result.Children.Add(A);
      Result.MeasureWidth(A.NaturalWidth); Result.H:=A.H; Result.Baseline:=A.Baseline;
    finally FMathStyle:=SavedMathStyle; end; Exit;
  end;
  if (Node.Kind=mkCommand) and (Node.Children.Count=1) and
     ((Node.Text='\overbrace') or (Node.Text='\underbrace')) then Exit(BraceBox(Node,Size));
  if (Node.Kind=mkCommand) and (Node.Children.Count=1) and
    ((Node.Text='\underline') or (Node.Text='\overline')) then begin
    if Node.Text='\overline' then A:=StyledChild(TMathNode(Node.Children[0]),FMathSize.Level,True,FDisplayMath)
    else A:=MathBox(TMathNode(Node.Children[0]),Size);
    Exit(BarBox(A,Node.ID,Node.Text='\overline',False));
  end;
  if (Node.Kind=mkCommand) and (Node.Children.Count=1) and
    ((Node.Text='\hat') or (Node.Text='\widehat') or (Node.Text='\reallywidehat') or (Node.Text='\bar') or
     (Node.Text='\vec') or (Node.Text='\dot') or (Node.Text='\ddot') or
     (Node.Text='\tilde') or (Node.Text='\widetilde') or (Node.Text='\breve') or (Node.Text='\check') or
     (Node.Text='\acute') or (Node.Text='\grave')) then
  begin
    A:=MathBox(TMathNode(Node.Children[0]),Size); Result:=TDraftBox.Create; Result.Color:=FDefaultColor;
    Result.Shape:=6; Result.Text:=Node.Text; Result.ID:=Node.ID; Result.Size:=Size;
    A.Y:=Max(0,Max(5,Min(12,A.W div 12))-InkTop(A));
    if (Node.Text='\hat') or (Node.Text='\widehat') or (Node.Text='\reallywidehat') then begin
      P:=Round(MeasureEm(Size)); Result.Art.AccentVariant:=0;
      if (Node.Text='\widehat') or (Node.Text='\reallywidehat') then begin
        Result.Art.AccentVariant:=1;
        if A.W>=P*1.03 then Result.Art.AccentVariant:=2;
        if A.W>=P*1.48 then Result.Art.AccentVariant:=3;
      end;
      case Result.Art.AccentVariant of
        0:Result.Art.AccentWidth:=Max(3,Round(P*0.30));
        1:Result.Art.AccentWidth:=Max(3,Round(P*0.58));
        2:Result.Art.AccentWidth:=Max(3,Round(P*1.03));
        3:Result.Art.AccentWidth:=Max(3,Round(P*1.48));
      end;
      if Node.Text='\reallywidehat' then Result.Art.AccentWidth:=Max(Result.Art.AccentWidth,A.W);
      Result.Art.AccentHeight:=Max(2,Round(P*0.19));
      A.Y:=Max(0,Result.Art.AccentHeight+1-InkTop(A));
    end;
    if (Node.Text='\dot') or (Node.Text='\ddot') then begin
      Em:=MeasureEm(Size);
      Result.Glyph:=ChooseTeXGlyph(Copy(Node.Text,2,MaxInt));
      Result.Art.AccentWidth:=Max(3,Round(Em*0.2)); Result.Art.AccentHeight:=Max(2,Round(Em*0.1));
      if Result.Glyph>=0 then begin
        Result.Art.AccentWidth:=Max(1,Round(TeXGlyphMetrics[Result.Glyph].Width*Em));
        Result.Art.AccentHeight:=Max(1,Round(TeXGlyphMetrics[Result.Glyph].Height*Em));
        A.Y:=Max(0,Round((TeXGlyphMetrics[Result.Glyph].Above-0.430556)*Em)-InkTop(A));
      end;
      Result.Art.LeftWidth:=Round(MathAccentSkew(SingleMathAtom(TMathNode(Node.Children[0])),FMathStyle)*Em);
    end;
    Result.W:=Max(8,A.W); Result.H:=A.H+A.Y; Result.Baseline:=A.Baseline+A.Y;
    Result.HasInkMetric:=True;
    Result.InkAbove:=A.Baseline-InkTop(A);
    Inc(Result.InkAbove,Max(1,Result.Art.AccentHeight)+1);
    Result.InkBelow:=Max(0,InkBottom(A)-A.Baseline);
    Result.Children.Add(A); Exit;
  end;
  if (Node.Kind=mkEnvironment) and (Node.Children.Count=1) then begin
    Grid:=MathGridKind(Node.Text);
    if Grid<>mgNone then Exit(ArrayBox(Node,Size,Grid));
  end;
  if Node.Kind=mkRow then
    for I:=0 to Node.Children.Count-1 do
      if TMathNode(Node.Children[I]).GridSeparator then
        Exit(GridBox(Node,Size,mgAlign));
  if Node.Kind=mkRow then Exit(SequenceBox(Node,0,Node.Children.Count-1,Size));
  if (Node.Kind=mkCommand) and (Node.Children.Count>0) and
     (IsExtensibleMathArrow(Copy(Node.Text,2,MaxInt)) or
      (Node.Text='\overrightarrow') or (Node.Text='\overleftarrow') or (Node.Text='\overleftrightarrow') or
      (Node.Text='\underrightarrow') or (Node.Text='\underleftarrow') or (Node.Text='\underleftrightarrow')) then begin
    Em:=MeasureEm(Size); Result:=TDraftBox.Create; Result.Color:=FDefaultColor; Result.ID:=Node.ID; Result.Size:=Size;
    ChildLevel:=Min(2,FMathSize.Level+1); OldLevel:=FMathSize.Level;
    if Copy(Node.Text,1,2)='\x' then FMathSize.Level:=ChildLevel;
    try
      A:=MathBox(TMathNode(Node.Children.Last),MathFontSize(FMathSize.Level)); B:=nil;
      if (Copy(Node.Text,1,2)='\x') and (Node.Children.Count>1) then B:=MathBox(TMathNode(Node.Children[0]),MathFontSize(FMathSize.Level));
    finally FMathSize.Level:=OldLevel; end;
    SpaceWidth:=Max(1.5,(A.W+Round(Em*0.6))/Em);
    if B<>nil then SpaceWidth:=Max(SpaceWidth,(B.W+Round(Em*0.6))/Em);
    if Copy(Node.Text,1,2)<>'\x' then SpaceWidth:=Max(0.8,A.W/Em);
    Command:=Copy(Node.Text,2,MaxInt);
    Index:=ChooseTeXGlyph('arrow-'+Command,SpaceWidth);
    Stack:=TDraftBox.Create; Stack.Size:=Size; Stack.Color:=FDefaultColor; Stack.W:=Round(SpaceWidth*Em);
    if Index<0 then MathArrow(Stack,Command,Em)
    else begin
      Stack.Shape:=8; Stack.Glyph:=Index;
      Stack.H:=Max(2,Round(TeXGlyphMetrics[Index].Height*Em));
      Stack.Baseline:=Round(TeXGlyphMetrics[Index].Above*Em);
    end;
    Result.W:=Max(A.W,Stack.W); A.X:=(Result.W-A.W) div 2; Stack.X:=(Result.W-Stack.W) div 2;
    if Copy(Node.Text,1,6)='\under' then begin
      Stack.Y:=InkBottom(A)+Max(1,Round(Em*0.1)); Result.Baseline:=A.Baseline;
    end else begin
      Stack.Y:=0;
      if Copy(Node.Text,1,2)='\x' then begin
        Stack.Y:=InkBottom(A)+Max(1,Round(Em*0.1)); Result.Baseline:=Stack.Y+Stack.Baseline;
      end else begin A.Y:=Stack.H+Max(1,Round(Em*0.1))-InkTop(A); Result.Baseline:=A.Y+A.Baseline; end;
    end;
    Result.H:=Max(A.Y+A.H,Stack.Y+Stack.H); Result.Children.Add(A); Result.Children.Add(Stack);
    if B<>nil then begin B.X:=(Result.W-B.W) div 2; B.Y:=Result.Baseline+Round(Em*0.3)-InkTop(B); Result.H:=Max(Result.H,B.Y+B.H); Result.Children.Add(B); end;
    Result.HasInkMetric:=True; Result.InkAbove:=Result.Baseline; Result.InkBelow:=Result.H-Result.Baseline; Exit;
  end;
  if Node.Children.Count=0 then
  begin
    if Node.Kind=mkCommand then begin
      Index:=MathFontGlyph(Node.Text);
      if Index>=0 then begin
        Result:=MathGlyphBox(Index,Node.ID,Size,UTF8Length(Node.Text));
        Result.Text:=SymbolDisplay(Copy(Node.Text,2,MaxInt)); Exit;
      end;
    end;
    S:=Node.Text;
    if Node.Kind=mkText then
      for I:=Length(S) downto 1 do if S[I] in [' ',#9,#10,#13] then Delete(S,I,1);
    if Trim(S)='' then S:='';
    if (Length(S)>1) and (S[1]='\') then
    begin
      S:=SymbolDisplay(Copy(Node.Text,2,MaxInt));
      if S='' then S:=Node.Text;
    end;
    PlainText:=S;
    if (Node.Kind=mkText) and not (((FMathStyle='\mathbb') and (BlackboardFont<>'')) or ((FMathStyle='\mathscr') and (ScriptFont<>'')) or ((FMathStyle='\mathfrak') and (FrakturFont<>''))) then S:=StyledMath(S,FMathStyle);
    if S='-' then S:='−';
    if (Node.Kind=mkCommand) and (UTF8Length(S)=1) then begin
      P:=UTF8Pos(S,'αβγδεζηθικλμνξοπρςστυφχψω');
      if P>0 then S:=UnicodeToUTF8($1D6FC+P-1)
      else begin
        P:=UTF8Pos(S,'ϵϑϰϕϱϖ');
        if P>0 then S:=UnicodeToUTF8($1D716+P-1);
      end;
    end;
    OldFont:=FDefaultFont; OldStyle:=FDefaultStyle; OldHeight:=FDefaultHeight;
    FDefaultFont:=MathFallbackFont; FDefaultHeight:=0; FDefaultStyle:=[];
    if (FMathStyle<>'') and (Node.Kind=mkText) and (S<>'') and (S[1] in ['a'..'z','A'..'Z']) then
    begin FDefaultFont:='Latin Modern Roman'; FDefaultStyle:=[fsItalic]; end;
    if FMathStyle='\mathit' then begin FDefaultFont:='Latin Modern Roman'; FDefaultStyle:=[fsItalic]; end;
    if FMathStyle='\mathrm' then begin FDefaultFont:='Latin Modern Roman'; FDefaultStyle:=[]; end;
    if FMathStyle='\mathbf' then begin FDefaultFont:='Latin Modern Roman'; FDefaultStyle:=[fsBold]; end;
    if FMathStyle='\mathsf' then begin FDefaultFont:='Latin Modern Sans'; FDefaultStyle:=[]; end;
    if FMathStyle='\mathtt' then begin FDefaultFont:='Latin Modern Mono'; FDefaultStyle:=[]; end;
    if (FMathStyle='\mathbb') and (BlackboardFont<>'') then begin FDefaultFont:=BlackboardFont; FDefaultStyle:=[]; end;
    if (FMathStyle='\mathscr') and (ScriptFont<>'') then begin FDefaultFont:=ScriptFont; FDefaultStyle:=[]; end;
    if (FMathStyle='\mathfrak') and (FrakturFont<>'') then begin FDefaultFont:=FrakturFont; FDefaultStyle:=[]; end;
    if (FMathStyle='\bm') or (FMathStyle='\boldsymbol') then Include(FDefaultStyle,fsBold);
    FMathLeaf:=True;
    try
      if FDisplayMath and ((Node.Text='\sum') or (Node.Text='\prod') or (Node.Text='\int') or (Node.Text='\oint')) then
        Result:=Leaf(S,Node.ID,Size*3 div 2,0)
      else Result:=Leaf(S,Node.ID,Size,0);
    finally FMathLeaf:=False; end;
    if (Node.Kind=mkText) and (FMathStyle='') and (S<>PlainText) then begin Result.GlyphText:=S; Result.Text:=PlainText; end;
    if (Node.Kind=mkText) and MathInkMetrics(PlainText,FMathStyle,IH,IDep) then begin
      Em:=MeasureEm(Size); Result.HasInkMetric:=True;
      Result.InkAbove:=Round(IH*Em); Result.InkBelow:=Round(IDep*Em);
    end;
    if not Result.Cached and (Node.Kind=mkCommand) then Result.SetAtomicStops(UTF8Length(Node.Text));
    if (Node.Kind=mkText) and ((Pos(' ',Node.Text)>0) or (Pos(#9,Node.Text)>0) or
       (Pos(#10,Node.Text)>0) or (Pos(#13,Node.Text)>0)) then
    begin
      VisibleStops:=Result.Stops;
      if Length(VisibleStops)=0 then begin
        SetLength(VisibleStops,UTF8Length(S)+1);
        SourceTextStops(FCanvas,S,Result.W,VisibleStops);
      end;
      Result.CharCount:=UTF8Length(Node.Text); SetLength(Result.Stops,Result.CharCount+1);
      Result.Stops[0]:=0; Index:=0; P:=1;
      for I:=1 to Result.CharCount do begin
        if not (NextUTF8CodePoint(Node.Text,P) in [9,10,13,32]) then Inc(Index);
        Result.Stops[I]:=VisibleStops[Min(Index,High(VisibleStops))];
      end;
    end;
    FDefaultFont:=OldFont; FDefaultStyle:=OldStyle; FDefaultHeight:=OldHeight;
    if (Node.ID>=0) and IsEmptyMathArgument(Node) and
      (not HideEditingMarks or ((ActiveGridTail>0) and (ActiveGridTail=Node.Parent.ID+1))) then
    begin Result.Shape:=3; Result.W:=Max(14,Size); Result.H:=Max(18,Size+4); Result.Baseline:=Result.H*4 div 5; Result.CharCount:=UTF8Length(Node.Text); end;
    Exit;
  end;
  if (Node.Kind=mkCommand) and (Node.Text='\substack') and (Node.Children.Count=1) then
    Exit(ArrayBox(Node,Size,mgSubarray));
  if IsDelimiterGroup(Node) then
  begin
    if Pos('\left',Node.Prefix)=1 then S:=Trim(Copy(Node.Prefix,6,MaxInt))+#1+Trim(Copy(Node.Suffix,7,MaxInt))
    else S:=Trim(Node.Prefix)+#1+Trim(Node.Suffix);
    A:=MathBox(TMathNode(Node.Children[0]),Size);
    I:=Pos(#1,S); Exit(DelimitedBox(A,Copy(S,1,I-1),Copy(S,I+1,MaxInt),Size,Node.ID,Pos('\left',Node.Prefix)=1));
  end;
  if IsStandaloneMathGroup(Node) and (Node.ID>=0) and not HideEditingMarks then
  begin
    Result:=TDraftBox.Create; Result.Color:=FDefaultColor; Result.Shape:=4; Result.ID:=Node.ID;
    A:=MathBox(TMathNode(Node.Children[0]),Size); A.X:=9; Result.Children.Add(A);
    Result.W:=A.W+18; Result.H:=A.H; Result.Baseline:=A.Baseline; Result.Size:=Size; Exit;
  end;
  Index:=Node.FractionStart;
  if Index>=0 then Exit(FractionBox(Node,Index,Size));
  if (Node.Kind=mkCommand) and (Node.Text='\sqrt') then
  begin
    Result:=TMeasuredMathBox.Create; Result.Color:=FDefaultColor;
    Result.Shape:=2; Result.ID:=Node.ID; Result.Size:=Size;
    Index:=0; B:=nil;
    if (Node.Children.Count>1) and (TMathNode(Node.Children[0]).Prefix='[') then begin
      B:=StyledChild(TMathNode(Node.Children[0]),2,False);
      Index:=1;
    end;
    if Index<Node.Children.Count then A:=StyledChild(TMathNode(Node.Children[Index]),FMathSize.Level,True,FDisplayMath)
    else A:=Leaf('',Node.ID,Size,0);
    Em:=MathPixels(Size);
    RuleThickness:=ExtensionParameter(8,0.04);
    Clearance:=RuleThickness*1.25;
    if FDisplayMath then Clearance:=RuleThickness+MathSymbols(FMathSize.Level).Dimension(5,0.430556)*Em/4;
    RadHeight:=MathExtent(A,True); RadDepth:=MathExtent(A,False);
    Result.Glyph:=ChooseTeXGlyph('radical',(RadHeight+RadDepth+Clearance+RuleThickness)/Em,@FMathSize);
    if Result.Glyph>=0 then begin
      IDep:=TeXGlyphMetrics[Result.Glyph].TeXDepth;
      RuleThickness:=TeXGlyphMetrics[Result.Glyph].TeXHeight*Em;
      SpaceWidth:=TeXGlyphMetrics[Result.Glyph].Advance*Em;
      Result.Art.AccentWidth:=Max(1,Round(TeXGlyphMetrics[Result.Glyph].Width*Em));
      Result.Art.AccentHeight:=Max(1,Round(TeXGlyphMetrics[Result.Glyph].Height*Em));
    end else begin
      Radical:=TeXFontMetric('cmsy10').Chars[$70];
      IDep:=Radical.Depth; RuleThickness:=Radical.Height*Em;
      SpaceWidth:=Max(4.0,Em*Radical.Width); Result.Art.AccentWidth:=Round(SpaceWidth);
      Result.Art.AccentHeight:=Round(Max((Radical.Height+IDep)*Em,
        RadHeight+RadDepth+Clearance+RuleThickness));
    end;
    { The LaTeX root index starts 5mu in and is followed by a -10mu kern. }
    IH:=0;
    if B<>nil then begin
      IH:=MathQuad(Size)*5/18; B.X:=Round(IH); IH:=B.NaturalWidth-IH;
    end;
    Result.Art.RuleY:=Round(IH);
    { make_radical uses the sign's height for the overbar and its top kern. }
    Clearance:=Clearance+Max(0,IDep*Em-(RadHeight+RadDepth+Clearance))/2;
    Result.Baseline:=Round(RadHeight+Clearance+RuleThickness);
    A.X:=Round(IH+SpaceWidth); A.Y:=Result.Baseline-A.Baseline;
    Result.Children.Add(A); Result.MeasureWidth(IH+SpaceWidth+A.NaturalWidth);
    Result.H:=Max(Result.Art.AccentHeight,A.Y+A.H);
    if B<>nil then begin
      { amsmath raises the index by 0.6 times the radical's height minus
        its depth, measured before rounding the painted sign. }
      IH:=RadHeight+Clearance+2*RuleThickness-Max(RadDepth,IDep*Em-RadHeight-Clearance);
      B.Y:=Result.Baseline-Round(0.6*IH)-B.Baseline;
      Result.Children.Add(B);
    end;
    I:=Max(0,-A.Y); if B<>nil then I:=Max(I,-B.Y);
    Inc(A.Y,I); if B<>nil then Inc(B.Y,I);
    Inc(Result.Baseline,I); Inc(Result.H,I); Result.Art.LeftWidth:=I;
    TMeasuredMathBox(Result).MeasureVertical(RadHeight+Clearance+2*RuleThickness,
      Max(RadDepth,IDep*Em-RadHeight-Clearance));
    Exit;
  end;
  Result:=TDraftBox.Create; Result.Color:=FDefaultColor;
  if Node.Kind=mkCommand then
  begin
    S:=SymbolDisplay(Copy(Node.Text,2,MaxInt)); if S='' then S:=Node.Text;
    B:=Leaf(S,-1,Size,0); Result.Children.Add(B); Result.W:=B.W+3;
  end;
  Above:=0; Below:=0;
  for I:=0 to Node.Children.Count-1 do
  begin
    S:=TMathNode(Node.Children[I]).Prefix;
    if (S<>'') and (S[1] in ['^','_']) then
      B:=ScriptBox(TMathNode(Node.Children[I]))
    else B:=MathBox(TMathNode(Node.Children[I]),Size);
    B.X:=Result.W; Result.MeasureWidth(Result.NaturalWidth+B.NaturalWidth);
    B.Y:=-B.Baseline;
    if (S<>'') and (S[1]='^') then Dec(B.Y,Size div 2)
    else if (S<>'') and (S[1]='_') then Inc(B.Y,Size div 2);
    Above:=Max(Above,-B.Y); Below:=Max(Below,B.Y+B.H);
    Result.Children.Add(B);
  end;
  Result.Baseline:=Above; Result.H:=Max(1,Above+Below);
  for I:=0 to Result.Children.Count-1 do
  begin B:=TDraftBox(Result.Children[I]); Inc(B.Y,Above); end;
  finally
    if LocalMacros<>nil then begin FMacroScopes.Delete(FMacroScopes.Count-1); Macros:=OuterMacros; LocalMacros.Free; end;
  end;
end;
function TParagraphDraft.CanReflow(Registry:TMacroRegistry):Boolean;
begin
  Result:=(FRoot<>nil) and FReusableWords and (Registry<>nil) and (Registry.Revision=FWordRegistryRevision);
end;
procedure TParagraphDraft.Layout(Canvas:TCanvas; Node:TMathNode; Width:Integer; Paragraph:Boolean; FontSize:Integer;
  Previous:TTeXLayout; const Source:string; Scale,PixelsPerEm:Double; PreparedStyles:TTeXStyles;
  PreparedTextStyle:PTeXTextStyle; PreparedShapes:PTextShapeCache; Edit:TParagraphEdit);
type TLineBreakKind=(lbPenalty,lbRestoreSkip,lbFill,lbParagraph);
     TListParagraph=record
       Gap:Integer;
       Indent:Double;
       Verse:Boolean;
     end;
     PLineSkipScope=^TLineSkipScope;
     TLineSkipScope=record Parent:PLineSkipScope; Saved:^TParagraphLengths; end;
var X,Y,LineStart,Above,Below,LineBaseline,AnchorShift,AnchorLine,LeftIndent,RightIndent,HeadingHang,AlignDepth,ListDepth,FontIndex,FieldIndex,DisplayBelow,DisplayBottom,PreviousBaseline,PreviousDepth,VerticalGlue:Integer; Reflow,LastWasSpace,AfterDisplay,CaptionFlow,LabelFlow,DescriptionFlow,HeadingUppercase:Boolean; Standalone:TDraftBox; Sections:TSectionState; ParagraphLineStyle:TTeXTextStyle;
    TextAlign:TParagraphAlignmentState; Shape:TParagraphShape; ParagraphLines:Integer;
    ColorScope:Integer;
    WrapBottom,WrapLeft,WrapRight:Integer;
    IndentPending,AutoIndent,UseClassIndent,SuppressNextIndent,RunInPending,ExplicitHorizontal:Boolean;
    ParagraphIndent:Double; SpaceFactor,LastPrinted:Integer; WordSkipRevision:QWord;
    WordSkips:array[Boolean] of TTeXGlue;
    SavedMacros,WorkingMacros:TMacroRegistry; MacroScopes:TList; RegistrySections:TSectionState; SeedSectionState:Boolean;
    NativeNode:TMathNode; NativeCommand:string; NativeP:Integer; SourceIndex:TMathSourceIndex;
    Footnotes:array of record Box,Anchor:TDraftBox; Number:string; Marginal,LocalNote:Boolean; end;
    FootnoteNumber,NoteIndex:Integer; NoteBox,NoteMark:TDraftBox;
    MarginWidth,MarginSep,MarginPush,MarginEm:Double; MarginPage,MarginBottom:Integer; MarginLeft:Boolean;
    TrackPageTimes,SuppressInterline,ParagraphOpen,HadParagraph:Boolean;
    PageSourceCursor,EnvironmentDepth:Integer; LineSkipScope:PLineSkipScope;
    ListParagraph:TListParagraph;
    ListLevels:array[Boolean] of Integer;
    PreviousRoot:TDraftBox;
    PreviousSource:string;
    NextRun,NextPart,RunCount:Integer;
  function InlineRunCount:Integer;
  var I:Integer; Child:TMathNode;
  begin
    Result:=0; FReusableWords:=False;
    if not Paragraph or not ShowSourceControls or MeasureOnly or FInheritedContext or
       (Previous<>nil) or (Generated<>nil) or (Node.Parent<>nil) or
       ((Macros<>nil) and Macros.Presentation) then Exit;
    for I:=0 to Node.Children.Count-1 do begin
      Child:=TMathNode(Node.Children[I]);
      if Child.Kind=mkProse then Continue;
      if (Child.Kind<>mkFormula) or not IsInlineFormula(Child) or Child.SourceEditing or
         (Child.SourcePreview<>nil) or Child.Hidden then Exit(0);
      Inc(Result);
    end;
    if (Result>0) and (HasMacroDefinitions(Node) or HasPageReferences(Source) or
       (Pos('\begin',Source)>0) or (Pos('\label',Source)>0) or (Pos('\tag',Source)>0)) then Exit(0);
    FReusableWords:=Macros<>nil;
    if FReusableWords then FWordRegistryRevision:=Macros.Revision;
  end;
  procedure SetAlignment(Mode:TParagraphAlignment);
  begin
    SetParagraphAlignment(TextAlign,Mode);
  end;
  function NoteMarker(const Number:string; ID:Integer; Points:Double; LocalNote:Boolean):TDraftBox;
  var Saved:TTeXTextStyle; SavedFont:string; SavedStyle:TFontStyles; SavedHeight:Integer; SavedHeading:Boolean; Part:TDraftBox;
  begin
    Saved:=FTextStyle; SavedFont:=FDefaultFont; SavedStyle:=FDefaultStyle; SavedHeight:=FDefaultHeight; SavedHeading:=FInHeading;
    try
      FTextStyle.Family:=FTextStyle.Roman; FTextStyle.Series:='m'; FTextStyle.Shape:='n';
      FTextStyle.Points:=TextScriptPoints(Points,Directory,Macros); FDefaultFont:=ResolveTeXFont('CMR10');
      FDefaultStyle:=[]; FDefaultHeight:=0; FInHeading:=False;
      if LocalNote then begin FTextStyle.Shape:='it'; Include(FDefaultStyle,fsItalic); end;
      Part:=Leaf(Number,ID,Max(1,Round(FMathBaseSize*FTextStyle.Points/DocumentFontSize)),0);
      Part.Anchored:=False;
      Result:=TDraftBox.Create; Result.Children.Add(Part); Result.W:=Part.W;
      { Raise the child, not the glyph's own baseline. Changing both height
        and baseline on a leaf otherwise leaves its ink on the body baseline. }
      Result.Baseline:=Part.Baseline+Round(FPointPixels*Points*0.4);
      Result.H:=Max(Part.H,Result.Baseline); Result.Nonbreaking:=True; Result.InlineFlow:=True;
    finally FTextStyle:=Saved; FDefaultFont:=SavedFont; FDefaultStyle:=SavedStyle; FDefaultHeight:=SavedHeight; FInHeading:=SavedHeading; end;
  end;
  function BuildNote(Body:TMathNode; Target:Integer=0; Marginal:Boolean=False):TDraftBox;
  var NoteDraft:TParagraphDraft;
  begin
    if FNoteDepth>=8 then Exit(Leaf('[nested note]',Body.ID,Max(6,FontSize-2),0));
    NoteDraft:=TParagraphDraft.Create;
    try
      InheritDraft(NoteDraft); NoteDraft.FNoteDepth:=FNoteDepth+1;
      ApplyTextStyle(NoteDraft.TextStyleSeed,'\normalfont\normalsize',Directory);
      if not Marginal then ApplyTextStyle(NoteDraft.TextStyleSeed,'\footnotesize',Directory);
      NoteDraft.SourceBase:=Body.SourceStart;
      if Target=0 then Target:=Width-55;
      NoteDraft.Layout(Canvas,Body,Target+20,True,FMathBaseSize,nil,Body.TeX,Scale,MeasureEm(FMathBaseSize));
      Result:=NoteDraft.DetachContent(Target); Result.H:=Max(1,Result.H);
    finally NoteDraft.Free; end;
  end;
  function NumberedHeading(const Name:string; Starred:Boolean):Boolean;
  begin
    if (Macros<>nil) and Macros.Sections.Enabled then begin
      Result:=Macros.AdvanceSection(Name,Starred,MacroScopes); Sections:=Macros.Sections;
    end else Result:=StepSection(Sections,SectionIndex(Name),Starred);
  end;
  function CJKLetter(B:TDraftBox):Boolean;
  begin
    Result:=(Length(B.Text) in [2..4]) and (B.Text[1]>=#128) and
      (UTF8Length(B.Text)=1) and ContainsCJK(B.Text);
  end;
  procedure CJKGlue(const Style:TTeXTextStyle; Box:TDraftBox);
  begin
    TextCJKGlue(Style,Max(1,Width-20-LeftIndent-RightIndent)/FEmFactor,
      ParagraphIndent,Box.GlueStretch,Box.GlueShrink);
    Box.GlueStretch:=Box.GlueStretch*FEmFactor; Box.GlueShrink:=Box.GlueShrink*FEmFactor;
  end;
  procedure BeginPageText(Index:Integer; const Spacing:TInterlineSpacing; Suppress:Boolean);
  begin
    if FFirstTextBox>=0 then Exit;
    FFirstTextBox:=Index; FTextEdges.Spacing:=Spacing;
    FTextEdges.StartsText:=True; FTextEdges.SuppressBefore:=Suppress;
  end;
  procedure EndPageText(Index,Bottom,Depth:Integer; Remainder:Double=0);
  begin
    FLastTextBox:=Index; FLastTextBottom:=Bottom-10;
    FTextEdges.EndDepth:=Depth; FTextEdges.BaselineRemainder:=Remainder;
  end;
  procedure NativeLines;
  var Items:TTeXInlineItems; Lines:TTeXLines; I,J,K,Start,Finish,Base,Depth,AboveLine,Offset,Gap:Integer;
      B,Part:TDraftBox; Ratio,Advance,SkipHeight,ExactOffset,BaseRemainder:Double; TrackText:Boolean;
      Spacing:TInterlineSpacing;
      Penalty:Int64; UnitPixels:Double; UnicodeText,Xe,HasDashes:Boolean;
      Skips:TTeXParagraphSkips; Measures:TLineMeasures;
    function Scaled(Value:Double):Double; inline;
    var Position:Single;
    begin
      { XeTeX stores native glyph positions at single precision before
        converting a word to scaled points with D2Fix. }
      if Xe then begin
        Position:=Value/UnitPixels;
        Result:=Trunc(Double(Abs(Position))+0.5)*UnitPixels;
        if Position<0 then Result:=-Result;
      end else Result:=Round(Value/UnitPixels)*UnitPixels;
    end;
    function MathGlueShift(Child:Integer):Double;
    var L,R,M:Integer;
    begin
      { Glue acts in source order: negative kerns may move a later child
        left of an earlier one without changing which glue precedes it. }
      L:=0; R:=Length(B.MathGlues);
      while L<R do begin
        M:=(L+R) div 2;
        if B.MathGlues[M].Child<=Child then L:=M+1 else R:=M;
      end;
      Result:=0; if L=0 then Exit;
      if Lines[I].Shrinking then Result:=Ratio*B.MathGlues[L-1].Shrink
      else Result:=Ratio*B.MathGlues[L-1].Stretch;
    end;
    procedure BuildItems;
    var I:Integer; B,Next:TDraftBox;
    begin
      HasDashes:=False; SetLength(Items,FRoot.Children.Count-LineStart);
      for I:=0 to High(Items) do begin
        B:=TDraftBox(FRoot.Children[LineStart+I]); Items[I].Width:=B.LineAdvance; Items[I].SplitAt:=0;
        Items[I].Glue:=not B.LinePenalty and ((B.StretchOrder<>goNormal) or B.InterCharacterGlue or
          ((B.Text<>'') and (Trim(B.Text)='') and (B.Shape=0)));
        Items[I].ExplicitGlue:=B.Shape=7;
        Items[I].StretchOrder:=B.StretchOrder; Items[I].ShrinkOrder:=B.ShrinkOrder; Items[I].KeepGlue:=B.KeepGlue;
        if Items[I].Glue and (Items[I].StretchOrder=goNormal) and not B.InterCharacterGlue and not B.Nonbreaking and
           (I>0) and (I<High(Items)) and CJKLetter(TDraftBox(FRoot.Children[LineStart+I-1])) and
           CJKLetter(TDraftBox(FRoot.Children[LineStart+I+1])) then begin
          { xeCJK's default CJKspace=false replaces even explicit source
            spaces/newlines between ideographs with CJKglue. }
          B.W:=Round(ParagraphLineStyle.CJKSpacing*MeasureEm(B.Size)); CJKGlue(ParagraphLineStyle,B);
          Items[I].Width:=B.W; B.InterCharacterGlue:=True;
        end;
        Items[I].Stretch:=B.GlueStretch; Items[I].Shrink:=B.GlueShrink;
        if UnicodeText and B.TextRun.Valid and (B.Shape=0) then begin
          Items[I].Width:=Scaled(Items[I].Width);
          if Items[I].StretchOrder=goNormal then Items[I].Stretch:=Scaled(Items[I].Stretch);
          if Items[I].ShrinkOrder=goNormal then Items[I].Shrink:=Scaled(Items[I].Shrink);
        end;
        if Items[I].ShrinkOrder<>goNormal then begin
          { line_break in TeX recovers from infinite shrink by giving it order
            zero. The coefficient then has the dimensions of TeX points. }
          Items[I].Shrink:=Items[I].Shrink*FPointPixels;
          Items[I].ShrinkOrder:=goNormal;
        end;
        if Items[I].Glue and not (B.MathGlue or B.InterCharacterGlue) and
           not B.TextRun.Valid and (Items[I].Stretch=0) and (B.W>0) then begin Items[I].Stretch:=B.W/2; Items[I].Shrink:=B.W/3; end;
        Items[I].BreakAfter:=(Items[I].Glue or B.BreakAfter) and not B.Nonbreaking;
        Items[I].PenaltyNode:=B.LinePenalty;
        if Items[I].Glue and (I>0) and (Items[I-1].PenaltyNode or Items[I-1].Glue) then Items[I].BreakAfter:=False;
        Items[I].BreakWidth:=B.HyphenWidth; Items[I].Penalty:=B.BreakPenalty;
        if Items[I].Glue and (I>0) then begin
          { TeX tries a break before the explicit kern made by italic
            correction. The kern survives only on unbroken lines. }
          Items[I].BreakWidth:=-TDraftBox(FRoot.Children[LineStart+I-1]).ItalicKern;
        end;
        if B.TextRun.Valid and (Pos('-',B.Text)>0) then HasDashes:=True;
        Items[I].Flagged:=(B.HyphenWidth>0) or (B.BreakAfter and (B.Text<>'') and (B.Text[Length(B.Text)]='-'));
        if Items[I].Flagged then
          if B.HyphenWidth>0 then Items[I].Penalty:=TextAlign.Penalties[lpHyphen]
          else Items[I].Penalty:=TextAlign.Penalties[lpExplicit];
        if B.BreakAfter and ContainsCJK(B.Text) and (I<High(Items)) then begin
          Next:=TDraftBox(FRoot.Children[LineStart+I+1]);
          if (Next.Text<>'') and (Pos(UTF8Copy(Next.Text,1,1),'，。！？、：；）》】」』')>0) then Items[I].BreakAfter:=False;
          if Pos(B.Text,'（【《「『')>0 then Items[I].BreakAfter:=False;
        end;
      end;
      { An empty caret field after a group belongs to the last visible line. }
      I:=High(Items);
      while I>0 do begin
        B:=TDraftBox(FRoot.Children[LineStart+I]);
        if (B.ID<0) or (B.W<>0) or (B.Text<>'') or (B.Shape<>0) or (B.Children.Count>0) or B.LinePenalty or Items[I].Glue then Break;
        Dec(I);
        if Items[I].Penalty>-10000 then Items[I].BreakAfter:=False;
      end;
    end;
    { Store candidate widths first. Materialize only the fragments needed
      on the chosen lines or shaped separately by the selected engine. }
    function OfferHyphens(Automatic:Boolean):Boolean;
    var Expanded:TTeXInlineItems; Item:TTeXInlineItem; Word:TDraftBox; Points:THyphenPoints;
        I,J,K,N,Code,LastLig:Integer; Position,Used,Dash,Correction:Double;
        Classic,AfterGlue,Literal:Boolean; Rules:THyphenExceptions; Kind:TTeXPenaltyKind;
      function Breaks:THyphenPoints;
      begin
        Result:=nil;
        if not Word.TextRun.Valid or (Word.Shape<>0) or (Word.Text='') or (Word.CharCount>=0)
           or Word.TextMonospaced or Word.NoHyphenation or Word.Nonbreaking or Word.Cached then Exit;
        Literal:=HasDashes and (Pos('-',Word.Text)>0);
        if Literal then begin
          Kind:=lpExplicit;
          if TextAlign.Penalties[Kind]<10000 then Result:=ExplicitHyphens(Word.Text);
        end else if Automatic and AfterGlue and ((I=0) or not Items[I-1].Flagged)
           and ((I=High(Items)) or (Items[I+1].BreakWidth=0))
           and ((TextAlign.Penalties[lpUpperCase]>0) or not (Word.Text[1] in ['A'..'Z'])) then begin
          Kind:=lpHyphen;
          Result:=TeXHyphenPoints(Word.Text,TextAlign.Penalties[lpLeftMin],TextAlign.Penalties[lpRightMin],Rules);
        end;
      end;
    begin
      Result:=False;
      Automatic:=Automatic and (TextAlign.Mode=paJustified) and (Xe or (TextAlign.Penalties[lpHyphen]<10000));
      if not Automatic and not HasDashes then Exit;
      Rules:=nil; if Macros<>nil then Rules:=Macros.Hyphenation;
      Classic:=not Xe and (TeXEngine<>'lualatex');
      { TeX and XeTeX look ahead from interword glue. LuaTeX also
        considers the first word of the paragraph. }
      AfterGlue:=TeXEngine='lualatex'; N:=0; Expanded:=nil;
      for I:=0 to High(Items) do begin
        Word:=TDraftBox(FRoot.Children[LineStart+I]);
        Item:=Items[I]; AfterGlue:=AfterGlue or Item.Glue;
        Points:=Breaks;
        if Points<>nil then begin
          if Expanded=nil then begin
            SetLength(Expanded,Length(Items)+Max(16,Length(Items) div 2)); N:=I;
            if I>0 then Move(Items[0],Expanded[0],I*SizeOf(Item));
          end;
          if N+Length(Points)+Length(Items)-I>Length(Expanded) then
            SetLength(Expanded,Max(Length(Expanded)*2,N+Length(Points)+Length(Items)-I));
          Dash:=0;
          if not Literal then begin
            Code:=TextGlyph(Word,45);
            if Code>=0 then Dash:=TeXGlyphMetrics[Code].Advance*Word.TextEm
            else Dash:=TeXFontMetric('cmr10').Chars[45].Width*Word.TextEm;
            if UnicodeText then Dash:=Scaled(Dash);
          end;
          Used:=0; K:=0; LastLig:=-1;
          for J in Points do begin
            while (K<High(Word.TextRun.Glyphs)) and (Word.TextRun.Glyphs[K+1].First<=J) do Inc(K);
            if K>High(Word.TextRun.Glyphs) then Break;
            Correction:=0;
            with Word.TextRun.Glyphs[K] do
              if First=J then begin
                Position:=X*Word.TextEm;
                if (K>0) and not Literal then Correction:=-Word.TextRun.Glyphs[K-1].Kern*Word.TextEm;
              end else begin
                { A classic ligature can contain one discretionary. Its two
                  alternatives have independent widths, not equal fractions. }
                if Literal or (Classic and (LastLig=K)) then Continue;
                LastLig:=K;
                Position:=(Word.TextRun.Width-ShapeWord(Word,Copy(Word.Text,J+1,MaxInt)).Width)*Word.TextEm;
                Correction:=ShapeWord(Word,Copy(Word.Text,1,J)).Width*Word.TextEm-Position;
              end;
            Expanded[N].Width:=Position-Used; Expanded[N].BreakWidth:=Dash;
            { XeTeX shapes fragments separately even on unbroken lines. }
            if Xe then begin
              Expanded[N].Width:=Scaled(Expanded[N].Width+Correction);
              Expanded[N].Separate:=Correction<>0;
            end else Expanded[N].BreakWidth:=Dash+Correction;
            Expanded[N].BreakAfter:=True; Expanded[N].Flagged:=True;
            Expanded[N].Penalty:=TextAlign.Penalties[Kind]; Expanded[N].SplitAt:=J;
            Inc(N); Used:=Position;
          end;
          if Xe then Item.Width:=Scaled(Word.LineAdvance-Used)
          else Item.Width:=Item.Width-Used;
        end;
        if Expanded<>nil then begin Expanded[N]:=Item; Inc(N); end;
      end;
      if Expanded=nil then Exit;
      SetLength(Expanded,N); Items:=Expanded; Result:=True;
    end;
    procedure SplitWords;
    var I,J,Start,Cut,Removed,At:Integer; Prefix,Word:TDraftBox; Tail:TNodeChildren;
    begin
      Removed:=0; Start:=0; At:=0;
      Tail:=Default(TNodeChildren);
      try
        for I:=0 to High(Lines) do with Lines[I] do begin
          J:=First;
          Dec(First,Removed); Dec(ContentFirst,Removed);
          while J<Finish do begin
            if Items[J].SplitAt=0 then begin
              Start:=0;
              if Tail.Count>0 then begin Tail.Transfer(At,FRoot.Children); Inc(At); end;
            end else if (J+1<Finish) and not Items[J].Separate then Inc(Removed)
            else begin
              { Rebuild only the affected tail in one pass. Inserting each
                prefix into the original list moves the same pointers repeatedly. }
              if Tail.Count=0 then Tail:=FRoot.Children.SplitOff(LineStart+J-Removed);
              Word:=TDraftBox(Tail[At]);
              Cut:=Items[J].SplitAt-Start; Start:=Items[J].SplitAt;
              Prefix:=TDraftBox.Create;
              try
                Prefix.ID:=Word.ID; Prefix.Size:=Word.Size; Prefix.FirstChar:=Word.FirstChar;
                Prefix.Text:=UTF8Copy(Word.Text,1,Cut);
                Prefix.Color:=Word.Color; Prefix.FontName:=Word.FontName; Prefix.FontStyle:=Word.FontStyle;
                Prefix.TextFont:=Word.TextFont; Prefix.TextOutlineFont:=Word.TextOutlineFont;
                Prefix.PixelHeight:=Word.PixelHeight; Prefix.TextFeatures:=Word.TextFeatures;
                Prefix.TextEm:=Word.TextEm; Prefix.H:=Word.H; Prefix.Baseline:=Word.Baseline;
                Prefix.BreakAfter:=True; Prefix.HyphenWidth:=Items[J].BreakWidth;
                ShapeTextBox(Prefix);
                FRoot.Children.Add(Prefix); Prefix:=nil;
              finally Prefix.Free; end;
              Inc(Word.FirstChar,Cut); UTF8Delete(Word.Text,1,Cut);
              Word.ReusableWord:=False; ShapeTextBox(Word);
              if (Word.ItalicKern<>0) and (Word.TextEm>0) then begin
                Word.TextRun.Width+=Word.ItalicKern/Word.TextEm;
                Word.W:=Round(Word.TextRun.Width*Word.TextEm);
              end;
            end;
            Inc(J);
          end;
          Dec(Finish,Removed); Dec(ContentFinish,Removed);
        end;
      finally Tail.Clear; end;
      BuildItems;
    end;
    procedure FindLines;
    var FullWidth,NarrowLines,Special,K:Integer; Extra:Double; HasPoints:Boolean; Original:TTeXInlineItems;
    begin
      FullWidth:=Max(1,Width-20-LeftIndent-RightIndent-HeadingHang); NarrowLines:=0;
      if (WrapBottom>Y) and (WrapLeft+WrapRight>0) then
        NarrowLines:=Ceil((WrapBottom-Y)/Max(1,MeasureEm(FontSize)*1.2));
      Special:=High(Shape.Lines);
      if (Shape.Lines=nil) and (Shape.HangIndent<>0) then Special:=Min(MaxInt,Abs(Int64(Shape.HangAfter)));
      if (Shape.Lines<>nil) or (Shape.HangIndent<>0) or (NarrowLines>0) then begin
        SetLength(Measures,Min(Length(Items),Max(Special-ParagraphLines,NarrowLines)+Int64(1)));
        for K:=0 to High(Measures) do begin
          Measures[K]:=LineMeasure(Shape,ParagraphLines+K,FullWidth,SkipHeight);
          if K<NarrowLines then begin
            Measures[K].Width:=Max(1,Measures[K].Width-WrapLeft-WrapRight);
            Measures[K].Indent:=Measures[K].Indent+WrapLeft;
          end;
        end;
      end;
      Original:=Items; HasPoints:=OfferHyphens(False);
      Lines:=BreakTeXLines(Items,FullWidth,Skips,HeadingHang,Measures,@TextAlign.Penalties,0,bpPreliminary);
      if Lines=nil then begin
        Items:=Original; Original:=nil;
        HasPoints:=OfferHyphens(True);
        Extra:=FTextStyle.Lengths.Width[llEmergencyStretch]*SkipHeight;
        Lines:=BreakTeXLines(Items,FullWidth,Skips,HeadingHang,Measures,@TextAlign.Penalties,Extra,bpHyphenated);
      end;
      if HasPoints then SplitWords;
    end;
  begin
    SkipHeight:=FPointPixels; UnitPixels:=Max(1e-9,FPointPixels/65536);
    UnicodeText:=FTextStyle.Encoding='TU'; Xe:=TeXEngine='xelatex';
    Skips:=ParagraphSkips(TextAlign,SkipHeight);
    BuildItems; FindLines;
    if FVerticalBox and (Lines<>nil) then FRoot.W:=Max(FRoot.W,Width-20);
    { TeX uses the baseline parameters in effect when the paragraph ends. }
    Spacing:=TextInterlineSpacing(FTextStyle,SkipHeight);
    TrackText:=PageLayout and ((EnvironmentDepth=0) or FInHeading);
    BaseRemainder:=0;
    for I:=0 to High(Lines) do begin
      Start:=Lines[I].ContentFirst; Finish:=Lines[I].ContentFinish;
      AboveLine:=0; Depth:=0;
      for J:=Start to Finish-1 do begin
        B:=TDraftBox(FRoot.Children[LineStart+J]); AboveLine:=Max(AboveLine,B.Baseline-InkTop(B)); Depth:=Max(Depth,InkBottom(B)-B.Baseline);
      end;
      Base:=Y+AboveLine;
      if PreviousBaseline>=0 then begin
        Advance:=BaseRemainder+PreviousDepth+AboveLine+InterlineGlue(Spacing,PreviousDepth,AboveLine);
        Base:=PreviousBaseline+Round(Advance); BaseRemainder:=Advance-Round(Advance);
      end;
      Offset:=10+LeftIndent;
      if I>0 then Inc(Offset,HeadingHang); Ratio:=Lines[I].Ratio;
      ExactOffset:=Offset+GlueAdvance(Skips[psLeft],Lines[I]); Gap:=0;
      if Measures<>nil then ExactOffset:=ExactOffset+Measures[Min(I,High(Measures))].Indent;
      for J:=Lines[I].First to Lines[I].Finish-1 do begin
        B:=TDraftBox(FRoot.Children[LineStart+J]); B.Hyphenated:=False; B.X:=Round(ExactOffset); B.Y:=Base-B.Baseline;
        { Font bounds can overlap even when the line breaker placed distinct rows. }
        B.StartsPageLine:=(I>0) and (J=Lines[I].First);
        if (J=Start) and (J+1<Finish) and B.Nonbreaking and (B.ID<0) and (B.H=0) then
          { The anonymous paragraph indent belongs to the first text box's line. }
          B.Y:=Base-TDraftBox(FRoot.Children[LineStart+J+1]).Baseline;
        if B.VerticalAdjustment and (B.Children.Count>0) then
          TDraftBox(B.Children[0]).Y:=Depth+Gap+Min(0,B.BreakGap);
        Inc(Gap,B.BreakGap);
        if Items[J].Glue then begin
          Advance:=0;
          if (J>=Start) and (J<Finish) then begin
            Advance:=Items[J].Width;
            if Lines[I].Shrinking then begin
              if Items[J].ShrinkOrder=Lines[I].GlueOrder then Advance:=Advance+Ratio*Items[J].Shrink;
            end else if Items[J].StretchOrder=Lines[I].GlueOrder then Advance:=Advance+Ratio*Items[J].Stretch;
          end;
          B.W:=Round(ExactOffset+Advance)-Round(ExactOffset);
          for K:=1 to High(B.Stops) do B.Stops[K]:=B.W;
        end else begin
          Advance:=Items[J].Width;
          if (Lines[I].GlueOrder=goNormal) and (Length(B.MathGlues)>0) and ((B.GlueStretch>0) or (B.GlueShrink>0)) then begin
            if Lines[I].Shrinking then Advance:=Advance+Ratio*B.GlueShrink else Advance:=Advance+Ratio*B.GlueStretch;
            for K:=0 to B.Children.Count-1 do begin
              Part:=TDraftBox(B.Children[K]);
              Part.X:=Round(ExactOffset+Part.X+MathGlueShift(K))-B.X;
            end;
            B.W:=Round(ExactOffset+Advance)-B.X;
          end;
        end;
        { TeX accumulates glue before rounding device coordinates. Rounding
          each individual CJK gap can move the last word by many pixels. }
        ExactOffset:=ExactOffset+Advance;
      end;
      if Lines[I].Hyphenated and (Finish>Start) then TDraftBox(FRoot.Children[LineStart+Finish-1]).Hyphenated:=True;
      if Lines[I].Finish>Lines[I].First then begin
        B:=TDraftBox(FRoot.Children[LineStart+Lines[I].Finish-1]);
        if FInHeading then B.KeepWithNext:=True;
        if I<High(Lines) then begin
          Penalty:=TextAlign.Penalties[ppInterline];
          if I=0 then Inc(Penalty,TextAlign.Penalties[ppClub]);
          if I=High(Lines)-1 then Inc(Penalty,TextAlign.Penalties[ppWidow]);
          if Items[Lines[I].Finish-1].Flagged then Inc(Penalty,TextAlign.Penalties[ppBroken]);
          B.PagePenalty:=EnsureRange(Penalty,-10000,10000);
        end;
      end;
      PreviousBaseline:=Base+Gap; PreviousDepth:=Depth; Y:=PreviousBaseline+Depth;
      if Finish>Start then begin
        if TrackText then begin
          BeginPageText(LineStart+Start,Spacing,SuppressInterline);
          EndPageText(LineStart+Finish-1,Y,Depth,BaseRemainder);
        end;
        SuppressInterline:=False;
      end;
    end;
    Inc(ParagraphLines,Length(Lines));
    if DescriptionFlow then begin Inc(LeftIndent,HeadingHang); HeadingHang:=0; end;
    X:=10+LeftIndent; LineStart:=FRoot.Children.Count; Above:=0; Below:=0; LineBaseline:=-1; LastWasSpace:=True;
  end;
  procedure ResetShape;
  begin
    Shape:=Default(TParagraphShape); Shape.HangAfter:=1; ParagraphLines:=0;
  end;
  procedure NewLine(EndsParagraph:Boolean=True);
  var I,Shift,EndX,Gap,FirstBox:Integer; B:TDraftBox; Em:Double;
    procedure RecordContribution;
    var J:Integer;
    begin
      if not TrackPageTimes then Exit;
      J:=Length(FPageContributions); SetLength(FPageContributions,J+1);
      FPageContributions[J].First:=FirstBox; FPageContributions[J].After:=FRoot.Children.Count;
      FPageContributions[J].SourceOffset:=PageSourceCursor;
    end;
  begin
    AnchorLine:=-1; ExplicitHorizontal:=False;
    if EndsParagraph then begin ParagraphOpen:=False; SpaceFactor:=1000; end;
    if LineStart=FRoot.Children.Count then begin
      if EndsParagraph then ResetShape;
      Exit;
    end;
    VerticalGlue:=0; FirstBox:=LineStart;
    if Reflow and not (TableCellLayout or CaptionFlow or HboxLayout) then begin
      NativeLines; if EndsParagraph then ResetShape; RecordContribution; Exit;
    end;
    if LineBaseline>=0 then LineBaseline:=Max(LineBaseline,Y+Above);
    Gap:=0;
    for I:=LineStart to FRoot.Children.Count-1 do begin
      B:=TDraftBox(FRoot.Children[I]);
      if LineBaseline>=0 then B.Y:=LineBaseline-B.Baseline else B.Y:=Y+Above-B.Baseline;
      if B.VerticalAdjustment and (B.Children.Count>0) then
        TDraftBox(B.Children[0]).Y:=Below+Gap+Min(0,B.BreakGap);
      Inc(Gap,B.BreakGap);
    end;
    if not HboxLayout and (TextAlign.Mode in [paCentered,paRaggedLeft]) then begin
      EndX:=0;
      for I:=LineStart to FRoot.Children.Count-1 do begin B:=TDraftBox(FRoot.Children[I]); EndX:=Max(EndX,B.X+B.W); end;
      Shift:=Max(0,Width-10-EndX); if TextAlign.Mode=paCentered then Shift:=Shift div 2;
      FRoot.OffsetChildren(Shift,0,LineStart);
    end;
    if LineBaseline>=0 then Y:=LineBaseline-Above;
    if CaptionFlow or HboxLayout then Inc(Y,Above+Below)
    else if TableCellLayout then begin
      Shift:=Round(FPointPixels*ClassBaseline(DocumentFontSize));
      Inc(Y,Max(Shift,Above+Below));
    end else begin
      Em:=FPointPixels;
      Inc(Y,Round(TextBaselineDistance(ParagraphLineStyle,Below/Em,Above/Em)*Em));
    end;
    Inc(Y,Gap);
    X:=10+LeftIndent; LineStart:=FRoot.Children.Count;
    Above:=0; Below:=0; LineBaseline:=-1; LastWasSpace:=not HboxLayout;
    if EndsParagraph then ResetShape else Inc(ParagraphLines);
    RecordContribution;
  end;
  procedure EndDisplay;
  begin
    if not AfterDisplay then Exit;
    Y:=DisplayBottom+DisplayBelow; FTextEdges.EndShrink:=0;
    if PreviousBaseline>=0 then Inc(PreviousBaseline,DisplayBelow);
    AfterDisplay:=False;
  end;
  procedure VerticalSkip(Pixels:Integer);
  var Extra:Integer;
  begin
    { LaTeX's addvspace coalesces adjacent environment skips. }
    Extra:=Max(0,Pixels-VerticalGlue); Inc(Y,Extra);
    if PreviousBaseline>=0 then Inc(PreviousBaseline,Extra);
    VerticalGlue:=Max(VerticalGlue,Pixels);
    if PageLayout and (FRoot.Children.Count=0) then FTextEdges.StartSkip:=EnsureRange(VerticalGlue,0,High(Word));
  end;
  procedure ParagraphBreak;
  begin
    NewLine; IndentPending:=True;
    if ListParagraph.Gap>0 then VerticalSkip(ListParagraph.Gap);
  end;
  function EnvironmentSkip(N:TMathNode; ItemGap:PDouble=nil; ParGap:PDouble=nil; Theorem:TTheoremInfo=nil):Integer;
  var Top,Between,Reduction:Double; P,Q,Breaks:Integer; VerticalStart:Boolean; Flex:TListFlex;
  begin
    TextListSpacing(FTextStyle,ListDepth,Directory,Top,Between,ItemGap,ParGap);
    if N.PreviewOrigin<>nil then N:=N.PreviewOrigin;
    P:=N.SourceStart-SourceBase; Breaks:=0;
    while (P>0) and (P<=Length(FSource)) and (FSource[P] in [' ',#9,#10,#13]) do begin
      if FSource[P]=#10 then Inc(Breaks); Dec(P);
    end;
    VerticalStart:=(P=0) or (Breaks>=2);
    if (P>0) and (P<=Length(FSource)) and (FSource[P]='}') then begin
      Q:=P; while (Q>0) and not (FSource[Q] in ['{','\']) do Dec(Q);
      VerticalStart:=VerticalStart or ((Q>=5) and (Copy(FSource,Q-4,5)='\end{'));
    end;
    Flex:=TextListFlex(FTextStyle,ListDepth); Reduction:=Flex.TopShrink;
    { amsthm sets both theorem skips after starting its list. }
    if (FStyles.TheoremSpacing<>thmList) and (Theorem<>nil) then begin
      if FStyles.TheoremSpacing=thmClass then begin
        Top:=TextBaselineSkip(FTextStyle)/2; Reduction:=Top*0.4;
      end else if Theorem.Style='remark' then begin Top:=Top/2; Reduction:=Reduction/2; end;
    end else begin
      if (FStyles.TheoremSpacing<>thmList) and (N.Text='proof') then begin
        Top:=6; Reduction:=0; VerticalStart:=True;
      end;
      if VerticalStart then begin
        Top:=Top+TextListPartSkip(FTextStyle,ListDepth,Directory);
        Reduction:=Reduction+Flex.PartShrink;
      end;
    end;
    if PageLayout and (FRoot.Children.Count=0) and (N.Text<>'thebibliography') then
      FTextEdges.StartShrink:=EnsureRange(Round(Reduction*FPointPixels),0,High(Word));
    Result:=Round(Top*FPointPixels)+ListParagraph.Gap;
  end;
  procedure StartParagraph;
  var Pixels:Integer; Gap:TDraftBox;
  begin
    if not Paragraph or ParagraphOpen or (EnvironmentDepth>0) or FInHeading or
      CaptionFlow or LabelFlow or TableCellLayout or HboxLayout then Exit;
    ParagraphOpen:=True;
    SuppressNextIndent:=False;
    { TeX's new_graf adds parskip before the first horizontal item. }
    if (PageLayout or HadParagraph) and (FTextStyle.Lengths.Width[llParSkip]<>0) then begin
      Pixels:=Round(FTextStyle.Lengths.Width[llParSkip]*FPointPixels);
      if Pixels<>0 then begin
        if PageLayout then begin
          Gap:=TDraftBox.Create; Gap.Y:=Y; Gap.VerticalAdjustment:=True; Gap.BreakGap:=Pixels;
          FRoot.Children.Insert(LineStart,Gap); Inc(LineStart);
        end;
        Inc(Y,Pixels);
        if PreviousBaseline>=0 then Inc(PreviousBaseline,Pixels);
      end;
    end;
    HadParagraph:=True;
  end;
  procedure Append(B:TDraftBox);
  var Desired,FitWidth,EndChar,RightEdge,I:Integer; Last,Glue:TDraftBox; LeftCJK,RightCJK,SkipIndent,Blank:Boolean;
  begin
    Blank:=(B.Text='') or (B.Text=' ') or (Trim(B.Text)='');
    SkipIndent:=SuppressNextIndent and not ParagraphOpen;
    if not ParagraphOpen and not (B.LinePenalty or B.VerticalAdjustment or B.VerticalAnchor) and
      ((B.W<>0) or (B.Text<>'') or (B.Children.Count>0) or ((B.Shape<>0) and (B.H>0))) then StartParagraph;
    if RunInPending and (not Blank or (B.Children.Count>0) or (B.Shape<>0)) then RunInPending:=False;
    if IndentPending and (not Blank or (B.Children.Count>0) or
       ((B.W>0) and (B.Shape in [8,11]))) then begin
      IndentPending:=False; ParagraphIndent:=0;
      if not SkipIndent and not FInHeading and (TextAlign.Mode=paJustified) and not CaptionFlow and not LabelFlow then begin
        if ListDepth>0 then ParagraphIndent:=ListParagraph.Indent
        else if AutoIndent and (UseClassIndent or FTextStyle.Lengths.IndentAssigned) then
          ParagraphIndent:=FTextStyle.Lengths.Width[llParIndent];
        if ParagraphIndent<>0 then begin
          Glue:=TDraftBox.Create; Glue.W:=Round(ParagraphIndent*FPointPixels);
          Glue.X:=X; Glue.Y:=Y; Glue.Nonbreaking:=True; Inc(X,Glue.W); FRoot.Children.Add(Glue);
        end;
      end;
    end;
    if Reflow and not (CaptionFlow or LabelFlow or TableCellLayout) and
       (FRoot.Children.Count>LineStart) then begin
      Last:=TDraftBox(FRoot.Children.Last); LeftCJK:=CJKLetter(Last); RightCJK:=CJKLetter(B);
      if (LeftCJK or RightCJK) and ((Last.Text<>'') or Last.InlineFlow) and
         ((B.Text<>'') or B.InlineFlow) and ((Last.Text='') or (Trim(Last.Text)<>'')) and
         ((B.Text='') or not Blank) and
         ((B.Text='') or (Pos(UTF8Copy(B.Text,1,1),',.;:!?)]}，。！？、：；）》】」』')=0)) and
         ((Last.Text='') or (Pos(UTF8Copy(Last.Text,UTF8Length(Last.Text),1),'([{（【《「『')=0)) then begin
        if LeftCJK and RightCJK then begin
          Glue:=TDraftBox.Create; Glue.Size:=B.Size;
          Glue.W:=Round(FTextStyle.CJKSpacing*MeasureEm(B.Size)); CJKGlue(FTextStyle,Glue);
        end else Glue:=Leaf(' ',-1,B.Size,0);
        Glue.Text:=''; Glue.InterCharacterGlue:=True; Glue.Stops:=nil; Glue.CharCount:=0;
        Last.BreakAfter:=False; Glue.BreakAfter:=True;
        Glue.X:=X; Inc(X,Glue.W); FRoot.Children.Add(Glue);
      end;
    end;
    if CaptionFlow or LabelFlow or TableCellLayout then B.Anchored:=False;
    if B.Anchored and not Reflow then
    begin
      Desired:=B.Art.Anchor.Top+B.Baseline+AnchorShift;
      if (AnchorLine>=0) and (B.Art.Anchor.Top+B.Baseline>AnchorLine+Max(5,B.H div 2)) then
      NewLine(False);
      if LineBaseline<0 then begin LineBaseline:=Max(Y+B.Baseline,Desired); Y:=LineBaseline-B.Baseline; end;
      if (AlignDepth=0) and ((LineStart=FRoot.Children.Count) or (not Reflow and not B.InlineFlow)) then
        X:=Max(X,B.Art.Anchor.Left);
      AnchorLine:=B.Art.Anchor.Top+B.Baseline;
    end;
    if not (LabelFlow or HboxLayout) and (not Reflow or TableCellLayout or CaptionFlow) and (X>10) then begin
      FitWidth:=B.W; EndChar:=UTF8Length(TrimRight(B.Text));
      if (EndChar<UTF8Length(B.Text)) and (EndChar<Length(B.Stops)) then FitWidth:=B.Stops[EndChar];
      RightEdge:=Width-10;
      if (FLayout<>nil) and (Length(FLayout.Anchors)>0) then RightEdge:=Width;
      if X+FitWidth>RightEdge then begin
        NewLine(False);
        if B.Anchored and not Reflow then begin
          AnchorShift:=Max(AnchorShift,Y+B.Baseline-B.Art.Anchor.Top-B.Baseline);
          LineBaseline:=B.Art.Anchor.Top+B.Baseline+AnchorShift;
        end;
      end;
    end;
    if Blank and (B.Text<>'') and (LastWasSpace or (not HboxLayout and (X=10))) then begin
      if not HboxLayout and (X=10) then B.Text:='';
      B.W:=0; for I:=0 to High(B.Stops) do B.Stops[I]:=0;
    end;
    if B.Text<>'' then LastWasSpace:=B.Text[Length(B.Text)] in [' ',#9,#10,#13]
    else if (B.Children.Count>0) or (B.W>0) or B.Cached then LastWasSpace:=False;
    B.X:=X; Inc(X,B.W);
    if TableCellLayout or HboxLayout then begin Above:=Max(Above,B.Baseline-InkTop(B)); Below:=Max(Below,InkBottom(B)-B.Baseline); end
    else begin Above:=Max(Above,B.Baseline); Below:=Max(Below,B.H-B.Baseline); end;
    FRoot.Children.Add(B);
  end;
  procedure AppendInsertion(B:TDraftBox);
  var Last:TDraftBox;
  begin
    if (LineStart=FRoot.Children.Count) and (LineStart>0) then begin
      Last:=TDraftBox(FRoot.Children.Last);
      if not (Last.Shape in [9,10]) and not AfterDisplay then begin
        B.VerticalAnchor:=True;
        B.X:=Last.X+Last.W; B.Y:=Last.Y+Last.Baseline-B.Baseline;
        FRoot.Children.Add(B); LineStart:=FRoot.Children.Count; Exit;
      end;
    end;
    Append(B);
  end;
  procedure AppendInlineFormula(Box:TDraftBox);
  var I,J,K,GlueIndex,ChildStart,ChildEnd,StopChild,LeadingChild,Start,Finish,Leading,Above,Depth:Integer;
      Part,Child,Glue:TDraftBox; GlueBoundary:Boolean;
  begin
    if not Reflow or CaptionFlow or TableCellLayout or
       (Box.Shape<>0) or ((Length(Box.MathBreaks)=0) and (Length(Box.MathGlues)=0)) then begin Append(Box); Exit; end;
    Start:=0; GlueIndex:=0; ChildEnd:=0;
    try
      for I:=0 to Length(Box.MathBreaks) do begin
        Finish:=Box.W; StopChild:=Box.Children.Count; GlueBoundary:=False;
        if I<Length(Box.MathBreaks) then begin
          Finish:=Box.MathBreaks[I].Offset; StopChild:=Box.MathBreaks[I].Child;
          GlueBoundary:=Box.MathBreaks[I].Glue;
        end;
        Part:=TDraftBox.Create; Part.ID:=Box.ID; Part.Size:=Box.Size; Part.InlineFlow:=True;
        Leading:=Finish; Above:=0; Depth:=0; ChildStart:=ChildEnd; LeadingChild:=ChildEnd;
        while ChildEnd<StopChild do begin
          Child:=TDraftBox(Box.Children.Transfer(ChildEnd,Part.Children));
          if (Child.W>0) and (Child.X<=Leading) then begin Leading:=Child.X; LeadingChild:=ChildEnd; end;
          Inc(ChildEnd);
          Dec(Child.Y,Box.Baseline);
          Above:=Max(Above,-Child.Y-InkTop(Child)); Depth:=Max(Depth,Child.Y+InkBottom(Child));
        end;
        if I=0 then Leading:=Start;
        if Leading<>Start then begin
          { Math glue following a break penalty is discarded at the start
            of the next line, just like TeX's post_line_break routine. }
          Glue:=TDraftBox.Create; Glue.W:=Leading-Start; Glue.Size:=Box.Size;
          Glue.InterCharacterGlue:=True; Glue.Nonbreaking:=True; Glue.MathGlue:=True;
          while (GlueIndex<Length(Box.MathGlues)) and (Box.MathGlues[GlueIndex].Child<=LeadingChild) and
                (Box.MathGlues[GlueIndex].Offset<=Leading) do begin
            Glue.GlueStretch:=Glue.GlueStretch+Box.MathGlues[GlueIndex].Stretch;
            Glue.GlueShrink:=Glue.GlueShrink+Box.MathGlues[GlueIndex].Shrink; Inc(GlueIndex);
          end;
          Append(Glue);
        end;
        while (GlueIndex<Length(Box.MathGlues)) and ((I=Length(Box.MathBreaks)) or
              (Box.MathGlues[GlueIndex].Child<ChildEnd)) do begin
          K:=Length(Part.MathGlues); SetLength(Part.MathGlues,K+1);
          Part.MathGlues[K].Offset:=Box.MathGlues[GlueIndex].Offset-Leading;
          Part.MathGlues[K].Child:=Box.MathGlues[GlueIndex].Child-ChildStart;
          Part.GlueStretch:=Part.GlueStretch+Box.MathGlues[GlueIndex].Stretch;
          Part.GlueShrink:=Part.GlueShrink+Box.MathGlues[GlueIndex].Shrink;
          Part.MathGlues[K].Stretch:=Part.GlueStretch; Part.MathGlues[K].Shrink:=Part.GlueShrink;
          Inc(GlueIndex);
        end;
        Part.W:=Max(0,Finish-Leading); Part.Baseline:=Above; Part.H:=Max(1,Above+Depth);
        if Length(Box.MathBreaks)=0 then Part.W:=Finish-Leading;
        Part.HasInkMetric:=True; Part.InkAbove:=Above; Part.InkBelow:=Depth;
        for J:=0 to Part.Children.Count-1 do begin
          Child:=TDraftBox(Part.Children[J]); Dec(Child.X,Leading);
          if Child.W=0 then Child.X:=Max(0,Child.X);
          Inc(Child.Y,Above);
        end;
        Part.BreakAfter:=(I<Length(Box.MathBreaks)) and not GlueBoundary;
        if Part.BreakAfter then
          case Box.MathBreaks[I].Penalty of
            700:Part.BreakPenalty:=TextAlign.Penalties[lpBinOp];
            500:Part.BreakPenalty:=TextAlign.Penalties[lpRel];
            else Part.BreakPenalty:=Box.MathBreaks[I].Penalty;
          end;
        if (Part.W<>0) or (Part.Children.Count>0) or Part.BreakAfter then Append(Part) else Part.Free;
        Start:=Finish;
        if GlueBoundary then begin
          { TeX packs explicit skips with their individual orders. A skip in
            inline math can stretch or shrink, while the break stays at the
            preceding operator penalty. Keep its editable source field. }
          Child:=TDraftBox(Box.Children.Take(ChildEnd)); Inc(ChildEnd);
          Child.Nonbreaking:=True; Child.MathGlue:=True;
          Inc(Start,Child.W); Append(Child);
        end;
      end;
    finally Box.Free; end;
  end;
  { A plain word edit keeps the field tree intact. Reuse the formula pieces
    owned by the previous paragraph, undoing only the glue adjustments made
    by line breaking. The new paragraph computes its own lines and hit map. }
  procedure MapInlineRun(var Run:TInlineRun; Formula:TMathNode);
  begin
    Run.ID:=Formula.ID; Run.Start:=Formula.SourceStart;
    Run.Finish:=Run.Start+MathSourceLength(Formula);
  end;
  procedure SaveInlineRun(var Run:TInlineRun; First:Integer; Formula:TMathNode; Size:Integer);
  var I,J,K:Integer; B:TDraftBox;
  begin
    Run.First:=nil;
    while First<FRoot.Children.Count do begin
      B:=TDraftBox(FRoot.Children[First]);
      if B.InlineFlow or B.MathGlue then Break;
      Inc(First);
    end;
    if First=FRoot.Children.Count then Exit;
    Run.First:=TDraftBox(FRoot.Children[First]); Run.Count:=FRoot.Children.Count-First;
    MapInlineRun(Run,Formula); Run.Size:=Size;
    K:=Run.Count;
    for I:=First to FRoot.Children.Count-1 do begin
      B:=TDraftBox(FRoot.Children[I]);
      { Explicit math skips can carry the empty text run of an insertion
        point. Their natural width is restored with the other glue. }
      if not (B.InlineFlow or B.MathGlue) or (B.TextRun.Valid and (B.Shape<>7)) then begin
        Run.First:=nil; Exit;
      end;
      if Length(B.MathGlues)>0 then Inc(K,B.Children.Count);
    end;
    SetLength(Run.Natural,K); K:=0;
    for I:=First to FRoot.Children.Count-1 do begin
      B:=TDraftBox(FRoot.Children[I]); Run.Natural[K]:=B.W; Inc(K);
      if Length(B.MathGlues)>0 then for J:=0 to B.Children.Count-1 do begin
        Run.Natural[K]:=TDraftBox(B.Children[J]).X; Inc(K);
      end;
    end;
  end;
  function RestoreInlineRun(var Run:TInlineRun; Formula:TMathNode; Size:Integer):Boolean;
  var I,J,K,Delta:Integer; B:TDraftBox;
    procedure Rebase(Box:TDraftBox);
    var L:Integer;
    begin
      if Box.ID>=0 then Inc(Box.ID,Delta);
      for L:=0 to Box.Children.Count-1 do Rebase(TDraftBox(Box.Children[L]));
    end;
  begin
    Result:=False;
    if (PreviousRoot=nil) or (Run.First=nil) or (Run.Size<>Size) then Exit;
    if (Edit=peReparse) and not Formula.MatchesSource(PreviousSource,Run.Start,Run.Finish) then Exit;
    Delta:=Formula.ID-Run.ID;
    while (NextPart<PreviousRoot.Children.Count) and (PreviousRoot.Children[NextPart]<>Run.First) do Inc(NextPart);
    if NextPart+Run.Count>PreviousRoot.Children.Count then Exit;
    EndDisplay; K:=0;
    for I:=1 to Run.Count do begin
      B:=TDraftBox(PreviousRoot.Children.Take(NextPart)); Inc(NextPart);
      if Delta<>0 then Rebase(B);
      B.W:=Run.Natural[K]; Inc(K); B.PagePenalty:=0; B.Hyphenated:=False;
      if B.MathGlue then for J:=1 to High(B.Stops) do B.Stops[J]:=B.W;
      if Length(B.MathGlues)>0 then for J:=0 to B.Children.Count-1 do begin
        TDraftBox(B.Children[J]).X:=Run.Natural[K]; Inc(K);
      end;
      Append(B);
    end;
    MapInlineRun(Run,Formula); Result:=True;
  end;
  function SavedSpace(ID,DefaultWidth:Integer):Integer;
  var Index,I,J,Trailing,Distance,Best,Width:Integer; SourceText,Tail:string;
  begin
    Result:=DefaultWidth; if (FLayout=nil) or CaptionFlow or TableCellLayout then Exit;
    Index:=AnchorFor(ID); Best:=MaxInt;
    for I:=0 to High(FLayout.Anchors) do
    begin
      if FLayout.Anchors[I].IsContainer then Continue;
      SourceText:=Copy(FLayout.Source,FLayout.Anchors[I].SourceStart+1,FLayout.Anchors[I].SourceLength);
      Tail:=Copy(SourceText,Length(TrimRight(SourceText))+1,MaxInt);
      if (Tail='') or (Pos(#10,Tail)>0) or (Pos(#13,Tail)>0) then Continue;
      Trailing:=UTF8Length(Tail); J:=FLayout.Anchors[I].CharCount;
      if (J<Trailing) or (J>=Length(FLayout.Anchors[I].Stops)) then Continue;
      Width:=Round((FLayout.Anchors[I].Stops[J]-FLayout.Anchors[I].Stops[J-Trailing])*FScale);
      if Width<=0 then Continue;
      Distance:=Abs(I-Index); if Index<0 then Distance:=I;
      if Distance<Best then begin Best:=Distance; Result:=Width; end;
    end;
  end;
  procedure CorrectItalic(SkipGlue:Boolean);
  var Last:TDraftBox; I,J,Code,Position,Shift:Integer; Extra:Double;
  begin
    I:=FRoot.Children.Count-1;
    while I>=LineStart do begin
      Last:=TDraftBox(FRoot.Children[I]);
      if (Last.W<>0) and not (SkipGlue and (Last.Text=' ')) then Break;
      Dec(I);
    end;
    if (I<LineStart) or (Last.ItalicKern<>0) or Last.Cached or Last.InlineFlow then Exit;
    Position:=I; I:=High(Last.TextRun.Glyphs); if I<0 then Exit;
    Code:=Last.TextRun.Glyphs[I].Code; if Code=32 then Exit;
    Extra:=0;
    if (FTextStyle.Encoding='TU') and (Last.TextOutlineFont<>'') then begin
      J:=RunGlyph(Last,I);
      if J>=0 then Extra:=TeXGlyphMetrics[J].ItalicCorrection(TeXEngine='lualatex');
    end else if (Last.TextFont<>'') and (Code>=0) and (Code<=255) then
      Extra:=TeXFontMetric(Last.TextFont).Chars[Code].Italic;
    if Extra<=0 then Exit;
    Last.ItalicKern:=Extra*Last.TextEm; Last.ReusableWord:=False;
    Last.TextRun.Width:=Last.TextRun.Width+Extra;
    Shift:=Round(Last.TextRun.Width*Last.TextEm)-Last.W;
    Inc(X,Shift); Inc(Last.W,Shift);
    while Position<FRoot.Children.Count-1 do begin
      Inc(Position); Last:=TDraftBox(FRoot.Children[Position]); Inc(Last.X,Shift);
    end;
  end;
  procedure ReadWordSkips;
  const Names:array[Boolean] of string=('spaceskip','xspaceskip');
  var Sentence:Boolean; P:Integer; Amount:TTeXQuantity; Space:THorizontalSpace;
  begin
    WordSkipRevision:=Macros.Revision;
    for Sentence:=False to True do begin
      P:=1; WordSkips[Sentence]:=Default(TTeXGlue);
      if not Macros.Lengths.Resolve(Names[Sentence],'',P,Amount) then Continue;
      SetSpaceValue(Space,Amount);
      WordSkips[Sentence]:=GlueInPixels(GlueInPoints(Space,0,0),FPointPixels);
    end;
  end;
  procedure WordGlue(Box:TDraftBox; Factor:Integer);
  var Font:TTeXFontMetric; Extra,NaturalSpace:Double; Sentence:Boolean;
    function SetSkip(const Skip:TTeXGlue):Boolean;
    begin
      Result:=(Skip.Width<>0) or (Skip.Stretch<>0) or (Skip.Shrink<>0); if not Result then Exit;
      if Box.TextEm>0 then Box.TextRun.Width:=Skip.Width/Box.TextEm;
      Box.W:=Round(Skip.Width); Box.GlueStretch:=Skip.Stretch; Box.GlueShrink:=Skip.Shrink;
      Box.StretchOrder:=Skip.StretchOrder; Box.ShrinkOrder:=Skip.ShrinkOrder;
    end;
  begin
    Box.WordFactor:=Factor;
    NaturalSpace:=Box.TextRun.Width; Sentence:=Factor>=2000;
    if (Macros<>nil) and (Macros.Lengths.Modified*[lmSpaceSkip,lmXSpaceSkip]<>[]) then begin
      if WordSkipRevision<>Macros.Revision then ReadWordSkips;
      if Sentence and SetSkip(WordSkips[True]) then Exit;
      SetSkip(WordSkips[False]);
    end;
    if (Factor=1000) or (Factor=0) then Exit;
    { TeX app_space scales stretch and shrink in opposite directions. }
    if Sentence then begin
      { OpenType derives extra space from the font, before a spaceskip override. }
      Extra:=0;
      if (FTextStyle.Encoding='TU') then begin
        if not Box.TextMonospaced or (TeXEngine<>'lualatex') then Extra:=NaturalSpace/3;
      end else if Box.TextFont<>'' then begin
        Font:=TeXFontMetric(Box.TextFont);
        if Length(Font.Parameters)>6 then Extra:=Font.Parameters[6];
      end;
      Box.TextRun.Width:=Box.TextRun.Width+Extra;
      if Box.TextRun.Valid then Box.W:=Round(Box.TextRun.Width*Box.TextEm);
    end;
    Box.GlueStretch:=Box.GlueStretch*Factor/1000;
    Box.GlueShrink:=Box.GlueShrink*1000/Factor;
  end;
  procedure Prose(N:TMathNode; Size:Integer);
  var P,A,I,First,Index,Last,SavedHeight,Breaks,EndChar,Gap,J,K,Q,Character:Integer;
      S,T,Part,SavedFont:string; B:TDraftBox; SavedStyle:TFontStyles; SavedColor:TColor; CJK:Boolean;
    function WordLeaf(const WordText:string; CharOffset:Integer; Factor:Integer=0):TDraftBox;
    var Old:TDraftBox;
    begin
      { Consume the previous line in source order. Formula runs have their own
        natural widths, so leave their leading box for RestoreInlineRun. }
      while (PreviousRoot<>nil) and (NextPart<PreviousRoot.Children.Count) do begin
        Old:=TDraftBox(PreviousRoot.Children[NextPart]);
        if Old.InlineFlow or Old.MathGlue or (Old.ReusableWord and (Old.ID>N.ID)) then Break;
        Inc(NextPart);
        if not Old.ReusableWord or (Old.ID<>N.ID) then Continue;
        if (Old.Text<>WordText) or (Old.Size<>Size) or (Old.WordFactor<>Factor) or Old.InterCharacterGlue then Break;
        Result:=TDraftBox(PreviousRoot.Children.Take(NextPart-1));
        Result.FirstChar:=CharOffset; Result.PagePenalty:=0; Result.Hyphenated:=False;
        if WordText=' ' then Result.W:=Round(Result.TextRun.Width*Result.TextEm);
        Exit;
      end;
      Result:=Leaf(WordText,N.ID,Size,CharOffset);
      Result.ReusableWord:=(WordText<>' ') or Result.TextRun.Valid;
      if WordText=' ' then begin WordGlue(Result,Factor); Result.ReleaseRun; end;
    end;
    procedure WordBox(const WordText:string; CharOffset:Integer; Ideograph:Boolean=False);
    var Part:TDraftBox; I,Bytes:Integer;
    begin
      Part:=WordLeaf(WordText,CharOffset);
      if CharOffset>0 then Part.Anchored:=False;
      if (Part.W>Width-20) and not LabelFlow and not Part.TextRun.Valid then begin
        Part.Free;
        I:=1;
        while I<=Length(WordText) do begin
          Bytes:=Max(1,UTF8CodepointSize(PChar(WordText)+I-1));
          Part:=Leaf(Copy(WordText,I,Bytes),N.ID,Size,CharOffset);
          Inc(I,Bytes); Inc(CharOffset);
          Part.Anchored:=False; Part.BreakAfter:=True; Append(Part);
        end;
      end else begin
        Part.BreakAfter:=Ideograph or ((WordText<>'') and (WordText[Length(WordText)]='-'));
        Append(Part);
      end;
    end;

  begin
    SavedFont:=FDefaultFont; SavedStyle:=FDefaultStyle; SavedHeight:=FDefaultHeight; SavedColor:=FDefaultColor;
    try
    S:=N.Text; if S='~' then S:=' ';

    { TeX ignores source whitespace in vertical mode. Retain an insertion
      marker between environments without making an extra line of text. }
    if Trim(S)<>'' then EndDisplay
    else if not HboxLayout and (((FVerticalBox or (S<>'') or
      ((N.Parent<>nil) and (N.Parent.Children.Count>1) and (N.Parent.Children[0]=N) and
       (TMathNode(N.Parent.Children[1]).Kind=mkTable))) and (LineStart=FRoot.Children.Count)) or
      ((FExpansionDepth=0) and (FRoot.Children.Count>0) and (MathSourceOffset(N)-SourceBase>=LastPrinted))) then begin
      B:=Leaf('',N.ID,Size,0); B.CharCount:=UTF8Length(S); SetLength(B.Stops,B.CharCount+1);
      B.VerticalAnchor:=True; B.X:=X; B.Y:=Y;
      if FRoot.Children.Count>0 then begin
        B.X:=TDraftBox(FRoot.Children.Last).X+TDraftBox(FRoot.Children.Last).W;
        B.Y:=TDraftBox(FRoot.Children.Last).Y+TDraftBox(FRoot.Children.Last).Baseline-B.Baseline;
      end;
      if LineStart=FRoot.Children.Count then Inc(LineStart);
      FRoot.Children.Add(B); Exit;
    end;

    Index:=AnchorFor(N.ID);
    if (Index>=0) and (FTextStyleDepth=0) and not DescriptionFlow then
    begin
      FDefaultFont:=FLayout.Anchors[Index].FontName;
      FDefaultStyle:=FDefaultStyle+FLayout.Anchors[Index].Style; FDefaultColor:=FLayout.Anchors[Index].Color;
      FDefaultHeight:=Max(1,Round(FLayout.Anchors[Index].FontHeight*FScale));
    end;
    if not Reflow and (FTextStyleDepth=0) and not DescriptionFlow and not CaptionFlow and not TableCellLayout and (Index>=0) and (FDefaultStyle=FLayout.Anchors[Index].Style) and (Round((FLayout.Anchors[Index].Bounds.Right-FLayout.Anchors[Index].Bounds.Left)*FScale)<=Width-20) and (S=Copy(FLayout.Source,FLayout.Anchors[Index].SourceStart+1,FLayout.Anchors[Index].SourceLength)) then
    begin
      Last:=Index;
      while (Last<=High(FLayout.Anchors)) and (FLayout.Anchors[Last].ID=FLayout.Anchors[Index].ID) do
      begin
        B:=Leaf(FLayout.Anchors[Last].Text,N.ID,Size,FLayout.Anchors[Last].FirstChar);
        StyleBox(B,Last); if Reflow then B.Anchored:=False; B.Cached:=True; B.Art.ImageBounds:=FLayout.Anchors[Last].Bounds;
        B.W:=B.Art.Anchor.Right-B.Art.Anchor.Left; B.H:=B.Art.Anchor.Bottom-B.Art.Anchor.Top; B.Baseline:=B.H*4 div 5;
        B.CharCount:=FLayout.Anchors[Last].CharCount; B.Stops:=Copy(FLayout.Anchors[Last].Stops);
        for I:=0 to High(B.Stops) do B.Stops[I]:=Round(B.Stops[I]*FScale);
        { Glue belongs to the advance, not to the cached picture. A tall
          delimiter in the next formula can overlap the prose line's font
          rectangle and must never be copied with the preceding word. }
        if FLayout.Anchors[Last].InkRight>B.Art.ImageBounds.Left then
          B.Art.ImageBounds.Right:=Min(B.Art.ImageBounds.Right,FLayout.Anchors[Last].InkRight);
        B.Art.ImageWidth:=Round((B.Art.ImageBounds.Right-B.Art.ImageBounds.Left)*FScale);
        { A compiled line-end has no glue. Reflow may put the next word on
          this line, so restore its space without stretching the cached ink. }
        EndChar:=UTF8Length(TrimRight(B.Text));
        if (EndChar<UTF8Length(B.Text)) and (EndChar<High(B.Stops)) and
           (B.Stops[High(B.Stops)]=B.Stops[EndChar]) then begin
          Gap:=SavedSpace(N.ID,TeXTextWidth(FCanvas,' '));
          Inc(B.W,Gap);
          for I:=EndChar+1 to High(B.Stops) do Inc(B.Stops[I],Gap);
        end;
        Append(B); Inc(Last);
      end;
      Exit;
    end;
    if S='' then begin
      B:=Leaf('',N.ID,Size,0);
      AppendInsertion(B);
      Exit;
    end;
    P:=1; First:=N.PreviewFirst;
    while P<=Length(S) do
    begin
      A:=P;
      if S[P] in [' ',#9,#10,#13] then
      begin
        Breaks:=0;
        while (P<=Length(S)) and (S[P] in [' ',#9,#10,#13]) do begin
          if S[P]=#10 then Inc(Breaks); Inc(P);
        end;
        if (Breaks>=2) and not (RunInPending or HboxLayout) then begin
          { The stored separator has source positions but no extra visible line.
            Keep its insertion stops beside the final content. }
          if MathSourceOffset(N)-SourceBase+P-1<Length(FSource) then ParagraphBreak;
          B:=Leaf('',N.ID,Size,First); B.CharCount:=P-A; SetLength(B.Stops,B.CharCount+1);
          AppendInsertion(B);
          Inc(First,P-A); Continue;
        end;
        if N.Text='~' then B:=WordLeaf(' ',First,1000) else B:=WordLeaf(' ',First,SpaceFactor);
        if not Reflow then B.W:=SavedSpace(N.ID,B.W);
        B.Nonbreaking:=N.Text='~';
        B.Anchored:=False; B.SetAtomicStops(P-A);
        Append(B); Inc(First,P-A); Continue;
      end;
      while (P<=Length(S)) and not (S[P] in [' ',#9,#10,#13]) do Inc(P);
      T:=Copy(S,A,P-A); if HeadingUppercase then T:=UTF8UpperCase(T);
      SpaceFactor:=TextSpaceFactor(T,SpaceFactor,FTextStyle.FrenchSpacing);
      if ContainsCJK(T) then begin
        { xeCJK inserts glue at script boundaries, while the Latin run still
          goes through the font's ligature and kern program as a whole. }
        J:=1; Character:=First;
        while J<=Length(T) do begin
          K:=J; CJK:=CJKCodePoint(NextUTF8CodePoint(T,J));
          if not CJK then while J<=Length(T) do begin
            Q:=J; if CJKCodePoint(NextUTF8CodePoint(T,Q)) then Break; J:=Q;
          end;
          Part:=Copy(T,K,J-K); WordBox(Part,Character,CJK); Inc(Character,UTF8Length(Part));
        end;
        First:=Character; Continue;
      end;
      WordBox(T,First);
      if HeadingUppercase then Inc(First,UTF8Length(Copy(S,A,P-A))) else Inc(First,UTF8Length(T));
    end;
    finally FDefaultFont:=SavedFont; FDefaultStyle:=SavedStyle; FDefaultHeight:=SavedHeight; FDefaultColor:=SavedColor; end;
  end;
  function BreakMarker(N:TMathNode; Size:Integer; Preserve:Boolean=False;
    LinePenalty:Boolean=False; Penalty:Integer=0; KeepNext:Boolean=False):TDraftBox;
  var Marker,Overlay:TDraftBox; I:Integer;
  begin
    if HideEditingMarks and not (Preserve or LinePenalty or KeepNext) then Exit(nil);
    Marker:=nil;
    if not HideEditingMarks then begin
      Marker:=Leaf('',N.ID,Size,0); Marker.Shape:=13; Marker.W:=Max(9,Round(MeasureEm(Size)*0.8));
      Marker.CharCount:=UTF8Length(N.Text); SetLength(Marker.Stops,Marker.CharCount+1);
      for I:=1 to Marker.CharCount do Marker.Stops[I]:=Marker.W;
      Marker.Y:=-Marker.Baseline;
    end;
    { An editing mark occupies neither horizontal space nor a line of its own. }
    Overlay:=TDraftBox.Create; Overlay.HasInkMetric:=True;
    if Marker<>nil then Overlay.Children.Add(Marker);
    Overlay.LinePenalty:=LinePenalty; Overlay.BreakPenalty:=Penalty;
    Overlay.Nonbreaking:=not LinePenalty; Overlay.BreakAfter:=LinePenalty;
    Overlay.KeepWithNext:=KeepNext;
    Overlay.X:=X; Overlay.Y:=Y;
    if (LineStart=FRoot.Children.Count) and not LinePenalty then Inc(LineStart);
    FRoot.Children.Add(Overlay);
    Result:=Overlay;
  end;
  procedure AddPageAdjustment(N:TMathNode; Size,Penalty:Integer; InParagraph:Boolean);
  var Box:TDraftBox;
  begin
    if HboxLayout then begin BreakMarker(N,Size); Exit; end;
    Box:=BreakMarker(N,Size,True);
    Box.VerticalBoundary:=not InParagraph;
    Box.HasPageAdjustment:=True; Box.PageAdjustment:=Penalty;
  end;
  procedure AppendLineBreak(N:TMathNode; Size,Penalty:Integer; Kind:TLineBreakKind;
    Gap:Integer=0; KeepNext:Boolean=False);
  var Space,Marker:TDraftBox; CloseLine:Boolean;
  begin
    if ((LineStart=FRoot.Children.Count) and not ExplicitHorizontal) or HboxLayout then begin BreakMarker(N,Size); Exit; end;
    Reflow:=True; Space:=nil;
    if (Kind<>lbPenalty) and (LineStart<FRoot.Children.Count) then begin
      Space:=TDraftBox(FRoot.Children.Last);
      if ((Space.Text<>'') and (Trim(Space.Text)='')) or (Space.InterCharacterGlue and not Space.KeepGlue) then begin
        FRoot.Children.Extract(Space); X:=Space.X;
        { Preserve the source stop for discarded space. LaTeX's ranked
          break commands reinsert positive glue after the penalty. }
        if (Kind<>lbRestoreSkip) or (Space.W<=0) then begin
          Space.W:=0; Space.GlueStretch:=0; Space.GlueShrink:=0;
          Space.StretchOrder:=goNormal; Space.ShrinkOrder:=goNormal;
        end;
      end else Space:=nil;
    end;
    Marker:=BreakMarker(N,Size,False,Kind<>lbParagraph,Penalty,KeepNext);
    CloseLine:=(Kind=lbParagraph) or ((Penalty<=-10000) and (TableCellLayout or CaptionFlow));
    if (Marker<>nil) and not CloseLine then begin
      Marker.BreakGap:=Gap;
      if Kind=lbFill then begin Marker.StretchOrder:=goFil; Marker.GlueStretch:=1; end;
    end;
    if Space<>nil then begin FRoot.Children.Add(Space); Inc(X,Space.W); LastWasSpace:=Space.W>0; end;
    if CloseLine then begin
      NewLine; Inc(Y,Gap);
      if PreviousBaseline>=0 then Inc(PreviousBaseline,Gap);
    end;
  end;
  procedure AddVerticalSpace(N:TMathNode; Size:Integer; const Space:THorizontalSpace; Primitive:Boolean);
  var Overlay,Marker:TDraftBox; Glue:TTeXGlue; Pixels:Integer; Horizontal,ShowMarker:Boolean;
  begin
    if HboxLayout then Exit;
    Horizontal:=not Primitive and ((FRoot.Children.Count>LineStart) or ExplicitHorizontal or AfterDisplay);
    Reflow:=True;
    EndDisplay; if Primitive then begin NewLine; IndentPending:=True; end;
    Glue:=ParagraphGlue(Space,FTextStyle,Directory);
    Pixels:=Round(Glue.Width*FPointPixels);
    ShowMarker:=not HideEditingMarks or (PageLayout and ShowSourceControls);
    if ShowMarker or (Horizontal and (Pixels<>0)) or PageLayout or FVerticalBox then begin
      Overlay:=TDraftBox.Create; Overlay.VerticalAdjustment:=True; Overlay.InlineFlow:=Horizontal;
      Overlay.HasInkMetric:=True; Overlay.Nonbreaking:=True; Overlay.Y:=Y;
      if FVerticalBox then begin
        Glue:=GlueInPixels(Glue,FPointPixels,False);
        Overlay.GlueStretch:=Glue.Stretch; Overlay.GlueShrink:=Glue.Shrink;
        Overlay.StretchOrder:=Glue.StretchOrder; Overlay.ShrinkOrder:=Glue.ShrinkOrder;
      end;
      Overlay.BreakGap:=Pixels; Overlay.ProtectedSkip:=Space.Kind=skProtected;
      if PageLayout and Overlay.ProtectedSkip and not Horizontal then Overlay.ID:=N.ID;
      if Horizontal then Overlay.X:=X
      else Overlay.X:=10+LeftIndent;
      if ShowMarker then begin
        Marker:=VerticalSpaceBox(N,Size,Pixels,Space.Width);
        if not Horizontal then Marker.Y:=Min(0,Pixels);
        Overlay.Children.Add(Marker);
      end;
      FRoot.Children.Add(Overlay);
    end;
    if Horizontal then Exit;
    Inc(Y,Pixels); if PreviousBaseline>=0 then Inc(PreviousBaseline,Pixels);
    if Primitive then VerticalGlue:=Pixels else VerticalGlue:=0;
    LineStart:=FRoot.Children.Count;
  end;
  function TextColorAt(N:TMathNode; const Name,Model:string):TColor;
  var P:Integer; Cmd,Local:string;
  begin
    if ColorScope<0 then begin
      P:=1; ColorScope:=0;
      while NextTeXCommand(Source,P,Cmd) do if IsColorDeclaration(Cmd) then begin ColorScope:=P; Break; end;
    end;
    if ColorScope>0 then begin
      P:=MathSourceOffset(N)-SourceBase-Length(N.Prefix);
      if P>=ColorScope then Local:=TeXContextDeclarations(Copy(Source,1,P),True);
    end;
    if Local='' then Result:=DocumentColor(Name,Model,HeadingContext,FDefaultColor)
    else Result:=DocumentColor(Name,Model,HeadingContext+LineEnding+Local,FDefaultColor);
  end;
  procedure BeginEmptyDisplay;
  var Blank:TDraftBox;
  begin
    { TeX enters horizontal mode before a display in vertical mode. The
      empty line supplies the first baseline and the display remains with it. }
    Blank:=TDraftBox.Create; Blank.Y:=Y; Blank.H:=1; Blank.Baseline:=1; Blank.KeepWithNext:=True;
    BeginPageText(FRoot.Children.Count,TextInterlineSpacing(FTextStyle,FPointPixels),SuppressInterline);
    FRoot.Children.Add(Blank); PreviousBaseline:=Y+1; PreviousDepth:=0;
  end;
  function DisplayFlex(Metric:TDisplayMetric):TPageFlex;
  var Amount:TTeXQuantity; P:Integer;
  begin
    P:=1;
    if (Macros=nil) or not (Metric in Macros.Lengths.Modified) or
       not Macros.Lengths.Resolve(DisplaySkipNames[Metric],'',P,Amount) then
      Amount:=ClassDisplaySkip(Round(FTextStyle.BasePoints),FTextStyle.SizeName,Metric);
    Result.Stretch:=EnsureRange(Round(FPointPixels*Amount.Stretch/ScaledPointsPerPoint),0,High(Word));
    Result.Shrink:=EnsureRange(Round(FPointPixels*Amount.Shrink/ScaledPointsPerPoint),0,High(Word));
  end;
  procedure AppendBlock(Box:TDraftBox);
  var I:Integer;
  begin
    if (Box.Children.Count=0) or not (Box.Children[0] is TPageRow) then begin
      FRoot.Children.Add(Box); Exit;
    end;
    Box.OffsetChildren(Box.X,Box.Y);
    for I:=0 to Box.Children.Count-1 do Box.Children.Transfer(I,FRoot.Children);
    Box.Free;
  end;
  procedure Walk(N:TMathNode; Size:Integer); forward;
  procedure WalkContent(N:TMathNode; Size:Integer);
  var I,Index,OldHeight,SavedIndent,ItemNumber,J,DisplayAbove,DisplayStart,EnvironmentSpace,LastLineRight,CaptionFirst,CaptionX,CaptionY:Integer; S,OldFont:string; OldStyle:TFontStyles; OldColor:TColor; Heading,AMSDisplay,ShortDisplay:Boolean; Child:TMathNode; Decoration:TDraftBox; Info:TTheoremInfo; Mark:TContextMark; P:Integer; Cmd,Key:string; Em,TopPoints,BetweenPoints:Double; Citation:TCitationSource; LinkBox:TDraftBox;
      SavedAlign:TParagraphAlignmentState; Alignment:TParagraphAlignment; SavedList:TListParagraph;
      SkipScope:TLineSkipScope; Scoped:Boolean; SavedShape:TParagraphShape; SavedWidth,SavedLineWidth:Integer;
      Penalty,LastCodeBaseline,TableBefore,TableAfter:Integer; Display:TLineMeasure;
      Ordered,HasItem,HasLabel,Bibliography:Boolean; ListIndent,LabelSeparation:Integer;
      PenaltyMode:TTeXPenaltyMode;
      PenaltyKind:TTeXPenaltyKind;
      BreakKind:TLineBreakKind; KeepNext:Boolean; LineGlue:TTeXGlue;
      OuterScope,LocalScope:TMacroRegistry; ListOptions:TNativeListOptions; ItemSkipPoints,ParagraphSkipPoints:Double;
      HeadingFormat:THeadingFormat; HeadingStyle:THeadingStyle; HeadingName,BeforeHeading,AfterHeading:string; HeadingStarred:Boolean;
      OldRight,OldHang,HeadingStart,Separator:Integer; WasHeading,OldUppercase:Boolean;
      OldTextDepth:Integer; FormatName:string; OldTextStyle:TTeXTextStyle; Declaration,Horizontal,SkipExplicitIndent,FontCommand:Boolean;
      Slide,Slides,Pause:Integer; Overlay:TBeamerOverlay; ItemState:TBeamerNodeState;
      Expanded,BraceNode,PreviewNode:TMathNode; FontSwitch:TMacroInfo; OldMarks:Boolean; Space:THorizontalSpace;
    function LayoutCommand:Boolean;
    var Skip:TParagraphSkipAssignment; LengthChange:TLayoutLengthAssignment; Saved:PLineSkipScope;
        IsSkip,IsLength:Boolean; Assignment:TTeXRegisterAssignment; Metric:TLengthMetric;
        Amount:TTeXQuantity; At:Integer; Lengths:TLengthContext; Quad,Ex,HSize:Double;
    begin
      Result:=False;
      if not N.LayoutChange and not UsesStandardDefinition(FontSwitch) then Exit;
      At:=P;
      if ShapeAssignment(Cmd) and not N.LayoutChange then begin
        Lengths:=DraftLengths(MeasureEm(Size),Width-20-LeftIndent-RightIndent,FPointPixels);
        TextFontUnits(FTextStyle,Directory,Quad,Ex);
        Lengths.Put(lmEm,Quad); Lengths.Put(lmEx,Ex);
        HSize:=(Width-20)/FPointPixels;
        if ReadParagraphShape(N.Text,Cmd,At,@Lengths,@Shape,@HSize) then begin
          { A local hsize assignment changes paragraph breaking, while
            LaTeX's linewidth retains its value in nested primitive boxes. }
          if Round(HSize*FPointPixels)<>Width-20 then begin
            if FLineWidth=0 then FLineWidth:=Width-20;
            FMathWidth:=EnsureRange(Round(HSize*FPointPixels),1,1000000);
            Width:=20+FMathWidth;
          end;
          Reflow:=True; Exit(True);
        end;
      end;
      if not N.LayoutChange and not SpacingAssignment(Cmd) then Exit;
      if Macros<>nil then Lengths:=Macros.Lengths else Lengths:=FontLengths(FTextStyle.Points);
      SetTextLengths(Lengths,FTextStyle);
      IsSkip:=ReadParagraphSkipAssignment(N.Text,Cmd,At,Skip,TeXEngine,@Lengths);
      IsLength:=not IsSkip and ReadLayoutLengthAssignment(N.Text,Cmd,At,LengthChange,
        [llTopSkip]+ParagraphLengthRegisters,TeXEngine,@Lengths);
      if N.LayoutChange and (Macros<>nil) then begin
        { Resolve relative units against the current face and update the
          scoped register for subsequent expressions and \the commands. }
        Result:=True; At:=1;
        if not ReadTeXRegisterAssignment(N.Text,At,Assignment,Macros) then Exit;
        Macros.ApplyRegister(Assignment,MacroScopes);
        if not IsLength and not IsSkip then begin
          { Aliases and integer scaling have no literal spacing argument. }
          if not LayoutMetric(Assignment.Name,Metric) or (Metric>=lmAboveDisplay) then Exit;
          At:=1;
          if not Macros.Lengths.Resolve(Assignment.Name,'',At,Amount) then Exit;
          IsSkip:=Metric>=lmLeftSkip; IsLength:=not IsSkip;
          if IsSkip then begin
            Skip:=Default(TParagraphSkipAssignment); Skip.Target:=SkipTargets[Metric];
            SetSpaceValue(Skip.Space,Amount);
          end else begin
            LengthChange:=Default(TLayoutLengthAssignment); LengthChange.Target:=LayoutTargets[Metric];
            LengthChange.Global:=Assignment.Global; SetSpaceValue(LengthChange.Space,Amount);
          end;
        end;
      end;
      Result:=IsSkip or IsLength;
      if IsSkip then begin
        ApplyParagraphSkip(TextAlign,Skip,ParagraphGlue(Skip.Space,FTextStyle,Directory));
        Reflow:=True;
      end else if IsLength and (LengthChange.Target<>llTopSkip) then begin
        ApplyParagraphLength(FTextStyle,LengthChange,Directory); Declaration:=True; Reflow:=True;
        if LengthChange.Global then begin
          Saved:=LineSkipScope;
          while Saved<>nil do begin
            CopyParagraphLength(Saved^.Saved^,FTextStyle.Lengths,LengthChange.Target);
            Saved:=Saved^.Parent;
          end;
        end;
      end;
    end;
    procedure ApplyHeading(const Code:string);
    begin
      HeadingStyle:=FStyles.Style(Code,@FTextStyle);
      FDefaultStyle:=[];
      if HeadingStyle.Bold then Include(FDefaultStyle,fsBold);
      if HeadingStyle.Italic then Include(FDefaultStyle,fsItalic);
      case HeadingStyle.Family of
        'sf':FDefaultFont:='Latin Modern Sans';
        'tt':FDefaultFont:='Latin Modern Mono';
        else FDefaultFont:=ResolveTeXFont('CMR10');
      end;
      if HeadingStyle.HasColor then FDefaultColor:=RGBToColor((HeadingStyle.Color shr 16) and 255,
        (HeadingStyle.Color shr 8) and 255,HeadingStyle.Color and 255);
      Size:=Max(1,Round(FMathBaseSize*HeadingStyle.Points/DocumentFontSize));
      FInHeading:=True;
    end;
    procedure GrayBrace(const Value:string);
    begin
      if HideEditingMarks then Exit;
      BraceNode:=TMathNode.Create(mkTextCommand,'\'+Value);
      try
        BraceNode.ID:=N.ID; Decoration:=TextSymbolBox(BraceNode,Size);
        if Decoration<>nil then begin Decoration.Color:=clGray; Decoration.Anchored:=False; Append(Decoration); end;
      finally BraceNode.Free; end;
    end;
    procedure ApplyDeclaration(const Value:string);
    begin
      ApplyTextStyle(FTextStyle,Value,Directory); Inc(FTextStyleDepth); Declaration:=True;
      FDefaultStyle:=[]; UseTextFamily;
    end;
    procedure MaybeCorrect(const Style:TTeXTextStyle; Face:TFontStyles; AtEnd:Boolean);
    var Offset:Integer; Origin:TMathNode;
    begin
      if (fsItalic in Face) or (Pos('it',Style.Shape)>0) or (Pos('sl',Style.Shape)>0) then Exit;
      Origin:=N; if N.PreviewOrigin<>nil then Origin:=N.PreviewOrigin;
      Offset:=MathSourceOffset(Origin);
      if AtEnd then begin
        Inc(Offset,MathSourceLength(Origin)-Length(Origin.Prefix));
        if (Offset<Length(FSource)+SourceBase) and (Offset>=SourceBase) and (FSource[Offset-SourceBase+1] in [',','.']) then Exit;
        Dec(Offset,Length(Origin.Suffix)+Length('\nocorr'));
      end;
      if (Offset>=SourceBase) and (Copy(FSource,Offset-SourceBase+1,Length('\nocorr'))='\nocorr') then Exit;
      CorrectItalic(True);
    end;
    function DescriptionLabel(LabelNode:TMathNode):TDraftBox;
    var Start,LabelX,LabelAbove,LabelBelow,LabelDepth,LabelHeight:Integer;
        Part:TDraftBox; LabelStyle:TTeXTextStyle; LabelFont:string; LabelFontStyle:TFontStyles;
        WasLabelFlow,WasSpace:Boolean;
    begin
      Result:=TDraftBox.Create; Result.Nonbreaking:=True; Result.HasInkMetric:=True;
      Start:=FRoot.Children.Count; LabelX:=X;
      LabelStyle:=FTextStyle; LabelDepth:=FTextStyleDepth; LabelFont:=FDefaultFont;
      LabelFontStyle:=FDefaultStyle; LabelHeight:=FDefaultHeight; WasLabelFlow:=LabelFlow; WasSpace:=LastWasSpace;
      ApplyTextStyle(FTextStyle,'\normalfont\bfseries',Directory); Inc(FTextStyleDepth);
      FDefaultFont:='Latin Modern Roman'; FDefaultStyle:=[fsBold]; FDefaultHeight:=0;
      LabelFlow:=True; LastWasSpace:=True;
      try
        Walk(LabelNode,Size);
        LabelAbove:=0; LabelBelow:=0;
        Result.Children:=FRoot.Children.SplitOff(Start);
        for Start:=0 to Result.Children.Count-1 do begin
          Part:=TDraftBox(Result.Children[Start]);
          Part.X:=Result.W; Inc(Result.W,Part.W); Result.Baseline:=Max(Result.Baseline,Part.Baseline);
          LabelAbove:=Max(LabelAbove,Part.Baseline-InkTop(Part)); LabelBelow:=Max(LabelBelow,InkBottom(Part)-Part.Baseline);
        end;
        Result.InkAbove:=LabelAbove; Result.InkBelow:=LabelBelow; Result.H:=Result.Baseline+LabelBelow;
        for Start:=0 to Result.Children.Count-1 do begin
          Part:=TDraftBox(Result.Children[Start]); Part.Y:=Result.Baseline-Part.Baseline;
        end;
      finally
        FTextStyle:=LabelStyle; FTextStyleDepth:=LabelDepth; FDefaultFont:=LabelFont;
        FDefaultStyle:=LabelFontStyle; FDefaultHeight:=LabelHeight; LabelFlow:=WasLabelFlow; LastWasSpace:=WasSpace;
        X:=LabelX; LineStart:=Min(LineStart,FRoot.Children.Count);
      end;
    end;
    function ListMargin:Integer;
    const Scale:array[0..5] of Double=(2.5,2.2,1.87,1.7,1,1);
    var BaseEm,Ex,Margin:Double;
    begin
      ClassFontUnits(EnsureRange(Round(FTextStyle.BasePoints),10,12),TeXEngine,BaseEm,Ex);
      Margin:=Scale[Min(ListDepth,High(Scale))];
      if Pos('twocolumn',HeadingContext)>0 then begin
        if ListDepth=0 then Margin:=2 else if ListDepth>=4 then Margin:=0.5;
      end;
      Result:=Round(Margin*BaseEm*FPointPixels);
    end;
    procedure ListMetrics(out TopSkip,Margin:Integer);
    var PointPixels,ListEm:Double; Options:string;
    begin
      TopSkip:=EnvironmentSkip(N,@ItemSkipPoints,@ParagraphSkipPoints); Margin:=ListMargin;
      PointPixels:=FPointPixels; ListEm:=PointPixels*FTextStyle.Points;
      Options:='';
      if (N.Children.Count>0) and (TMathNode(N.Children[0]).Kind=mkOptional) then
        Options:=ArgumentContent(TMathNode(N.Children[0]));
      Mark:=nil;
      if (Context<>nil) and (N.Text='enumerate') then Mark:=Context.Mark(ContextOffset+N.SourceStart);
      if Mark is TListMark then ListOptions:=TListMark(Mark).Options
      else ListOptions:=NativeListOptions(HeadingContext,Options,N.Text,ListDepth);
      OldRight:=RightIndent;
      LabelSeparation:=DraftDimension(ListOptions.LabelSep,ListEm,Width,Round(0.5*ListEm),PointPixels);
      if ListOptions.RightMargin<>'' then Inc(RightIndent,DraftDimension(ListOptions.RightMargin,ListEm,Width,0,PointPixels));
      if ListOptions.TopSep<>'' then begin
        TopSkip:=DraftDimension(ListOptions.TopSep,ListEm,Width,TopSkip,PointPixels);
        if FRoot.Children.Count=0 then FTextEdges.StartShrink:=0;
      end;
      if ListOptions.LeftMargin<>'' then Margin:=DraftDimension(ListOptions.LeftMargin,ListEm,Width,Margin,PointPixels);
      if ListOptions.ItemSep<>'' then ItemSkipPoints:=TeXStyleDimension(ListOptions.ItemSep,FTextStyle.Points);
      if ListOptions.Parsep<>'' then ParagraphSkipPoints:=TeXStyleDimension(ListOptions.Parsep,FTextStyle.Points);
      BetweenPoints:=ItemSkipPoints+ParagraphSkipPoints;
    end;
    procedure EnterList;
    begin
      Inc(ListDepth); SavedList:=ListParagraph; ListParagraph:=Default(TListParagraph);
      ListParagraph.Gap:=Round(ParagraphSkipPoints*FPointPixels);
      if ListOptions.ParIndent<>'' then ListParagraph.Indent:=TeXStyleDimension(ListOptions.ParIndent,FTextStyle.Points);
    end;
    procedure LeaveList;
    begin
      Dec(ListDepth); ListParagraph:=SavedList; RightIndent:=OldRight;
    end;
    procedure BibliographyHeading;
    var Title:TMathNode; Sample:TDraftBox; At:Integer;
    begin
      { Standard classes use a starred heading and measure the widest label
        supplied to the environment, including its square brackets. }
      Title:=TMathNode.Create(mkGroup);
      try
        Title.ID:=-1; Title.SectionChange:=True;
        if FStyles.HasChapters then Title.Prefix:='\chapter*{' else Title.Prefix:='\section*{';
        Title.Suffix:='}'; Title.Add(TMathNode.Create(mkProse,FStyles.BibliographyTitle)).ID:=-1;
        Walk(Title,Size);
      finally Title.Free; end;
      At:=1; ReadTeXCommand(N.Prefix,At); ReadTeXGroup(N.Prefix,At,'{','}');
      Sample:=Leaf('['+ReadTeXGroup(N.Prefix,At,'{','}')+']',-1,Size,0);
      ListIndent:=Sample.W+LabelSeparation; Sample.Free;
      EnvironmentSpace:=0; ListOptions.Start:=1;
    end;
    procedure ListLabel(LabelBox:TDraftBox);
    var Holder:TDraftBox; Flex:TListFlex;
    begin
      { ltlists places the label in the margin. Only the excess width of
        a long label advances the first word of the item. }
      if PageLayout and HasItem and (ListOptions.ItemSep='') and (ListOptions.Parsep='') then begin
        Flex:=TextListFlex(FTextStyle,ListDepth-1);
        Holder:=TListItemBox.Create;
        with TListItemBox(Holder).Above do begin
          Stretch:=Min(High(Word),Round(Flex.ItemStretch*FPointPixels));
          Shrink:=Min(High(Word),Round(Flex.ItemShrink*FPointPixels));
        end;
      end else Holder:=TDraftBox.Create;
      Holder.Children.Add(LabelBox);
      Holder.H:=LabelBox.H; Holder.Baseline:=LabelBox.Baseline;
      Holder.W:=Max(0,LabelBox.W+LabelSeparation-(LeftIndent-SavedIndent)); Holder.Nonbreaking:=True;
      if Bibliography and HasLabel then LabelBox.X:=SavedIndent-LeftIndent
      else LabelBox.X:=Holder.W-LabelBox.W-LabelSeparation;
      X:=10+LeftIndent;
      Append(Holder); LastWasSpace:=True;
    end;
    procedure QuotedText;
    var K,Margin,TopSkip:Integer; PointPixels,BaseEm,Ex:Double; WasReflow:Boolean;
    begin
      EndDisplay; NewLine; TopSkip:=EnvironmentSkip(N,@ItemSkipPoints,@ParagraphSkipPoints); Margin:=ListMargin;
      PointPixels:=FPointPixels;
      WasReflow:=Reflow; Reflow:=True;
      SavedIndent:=LeftIndent; OldRight:=RightIndent; OldHang:=HeadingHang; HeadingHang:=0;
      Inc(LeftIndent,Margin); Inc(RightIndent,Margin); EnterList;
      ListParagraph.Verse:=N.Text='verse';
      if N.Text='quotation' then ListParagraph.Gap:=0;
      if N.Text<>'quote' then begin
        ClassFontUnits(EnsureRange(Round(FTextStyle.Points),10,12),TeXEngine,BaseEm,Ex);
        ListParagraph.Indent:=1.5*BaseEm;
        if ListParagraph.Verse then begin
          Inc(LeftIndent,Round(ListParagraph.Indent*PointPixels));
          ListParagraph.Indent:=-ListParagraph.Indent;
        end;
      end;
      try
        VerticalSkip(TopSkip); X:=10+LeftIndent; IndentPending:=True;
        for K:=0 to N.Children.Count-1 do Walk(TMathNode(N.Children[K]),Size);
        NewLine; VerticalSkip(TopSkip);
      finally
        LeftIndent:=SavedIndent; HeadingHang:=OldHang;
        LeaveList; Reflow:=WasReflow; X:=10+LeftIndent; IndentPending:=False;
      end;
    end;
    procedure DescriptionList;
    var Body,Item,Part:TMathNode; LabelBox,Gap:TDraftBox;
        K,L,M,Count,Indent,Hang,ItemSkip,TopSkip:Integer; WasReflow,WasDescription:Boolean;
        ListAlignment:TParagraphAlignmentState;
    begin
      EndDisplay; NewLine; ListMetrics(TopSkip,ListIndent);
      Indent:=LeftIndent; Hang:=HeadingHang; ListAlignment:=TextAlign; WasReflow:=Reflow; WasDescription:=DescriptionFlow;
      SetAlignment(paJustified); Reflow:=True; DescriptionFlow:=True;
      ItemSkip:=Round(BetweenPoints*FPointPixels); VerticalSkip(TopSkip);
      EnterList; Count:=0;
      try
        for K:=0 to N.Children.Count-1 do begin
          Body:=TMathNode(N.Children[K]);
          for L:=0 to Body.Children.Count-1 do begin
            Item:=TMathNode(Body.Children[L]); if Pos('\item',MathPreviewNode(Item).Prefix)<>1 then Continue;
            NewLine; if Count>0 then VerticalSkip(ItemSkip); Inc(Count);
            LeftIndent:=Indent; HeadingHang:=ListIndent; X:=10+Indent;
            if MathPreviewNode(Item)<>Item then begin Walk(Item,Size); NewLine; Continue; end;
            for M:=0 to Item.Children.Count-1 do begin
              Part:=TMathNode(Item.Children[M]); if Part.Kind<>mkOptional then Continue;
              LabelBox:=DescriptionLabel(Part); Append(LabelBox);
            end;
            Gap:=TDraftBox.Create; Gap.W:=LabelSeparation; Gap.InlineFlow:=True; Gap.Nonbreaking:=True; Append(Gap);
            LastWasSpace:=True;
            for M:=0 to Item.Children.Count-1 do begin
              Part:=TMathNode(Item.Children[M]); if Part.Kind<>mkOptional then Walk(Part,Size);
            end;
            NewLine;
          end;
        end;
        if Count>0 then VerticalSkip(TopSkip);
      finally
        LeaveList; LeftIndent:=Indent; HeadingHang:=Hang; TextAlign:=ListAlignment; Reflow:=WasReflow; DescriptionFlow:=WasDescription; X:=10+LeftIndent;
      end;
    end;
  begin
    OldTextDepth:=FTextStyleDepth; OldTextStyle:=FTextStyle; SavedAlign:=TextAlign; Declaration:=False;
    Scoped:=N.Kind in [mkGroup,mkEnvironment];
    if N.Kind=mkEnvironment then Inc(EnvironmentDepth);
    if Scoped then begin
      SavedShape:=Shape; SavedWidth:=Width; SavedLineWidth:=FLineWidth;
      SkipScope.Parent:=LineSkipScope; SkipScope.Saved:=@OldTextStyle.Lengths; LineSkipScope:=@SkipScope;
    end;
    OldMarks:=HideEditingMarks;
    if IsProseGroup(N) then HideEditingMarks:=True;
    FormatName:=ProseFormatName(N);
    if (FormatName<>'') and (FormatName<>'\underline') then Inc(FTextStyleDepth);
    OuterScope:=Macros; LocalScope:=nil;
    if (N.Kind in [mkGroup,mkEnvironment]) and HasMacroDefinitions(N) and (Macros<>nil) then begin
      LocalScope:=Macros.Clone; Macros:=LocalScope; MacroScopes.Add(Macros);
    end;
    try
    if (BeamerNodeRole(N)='usebeamerfont') or (BeamerNodeRole(N)='usebeamercolor') then begin
      if N.Children.Count=0 then Exit;
      S:=TMathNode(N.Children[0]).TeX; P:=1; S:=ReadTeXGroup(S,P,'{','}');
      if BeamerNodeRole(N)='usebeamerfont' then begin
        S:=PresentationTheme.Font(S);
        if Pos('\usebeamerfont*',N.Prefix)=1 then begin
          Key:='\sffamily'; if PresentationTheme.Settings.Serif then Key:='\rmfamily';
          S:='\normalfont'+Key+S;
        end;
        ApplyDeclaration(S);
      end
      else begin
        P:=1; ReadTeXCommand(N.Prefix,P); Key:=ReadTeXGroup(N.Prefix,P,'[',']');
        if (Key='fg') or (Key='bg') then FDefaultColor:=PresentationTheme.Color(S,Key='bg');
      end;
      Exit;
    end;
    PreviewNode:=MathPreviewNode(N);
    if (Macros<>nil) and Macros.Presentation and (PreviewNode.Kind=mkEnvironment) and
      ((PreviewNode.Text='frame') or ((N=PreviewNode) and
      ((N.Text='columns') or (N.Text='block') or (N.Text='alertblock') or
       (N.Text='exampleblock') or (N.Text='overlayarea') or (N.Text='overprint') or Macros.IsTheorem(N.Text)))) then begin
      EndDisplay; NewLine; Slides:=0;
      if (PreviewNode.Text='frame') and PageLayout then Slides:=BeamerSlideCount(PreviewNode,PresentationTheme.Settings.Mode);
      for Slide:=Ord(Slides>0) to Slides do begin
        Pause:=1; Overlay:=DecodeBeamerOverlay(BeamerNodeSpec(N),PresentationTheme.Settings.Mode,Slide,Pause);
        if PageLayout and not Overlay.Active then Continue;
        Decoration:=BeamerBox(PreviewNode,Size,Width-20-LeftIndent-RightIndent,Slide);
        if N<>PreviewNode then Decoration:=SourcePreviewBox(N,Decoration,
          DefinitionBox(TMathNode(N.Children[0]),Size,Decoration.W),False,0);
        Decoration.X:=10+LeftIndent; Decoration.Y:=Y; Decoration.Slide:=Slide;
        FRoot.Children.Add(Decoration); Inc(Y,Decoration.H); LineStart:=FRoot.Children.Count;
      end;
      X:=10+LeftIndent; PreviousBaseline:=-1; PreviousDepth:=0; LastWasSpace:=True; Exit;
    end;
    if ((N.Kind=mkSource) or IsProseGroup(N)) and (N.SourcePreview<>nil) then begin
      EndDisplay; Append(ProseSourceBox(N,Size,Width-20-LeftIndent)); Exit;
    end;
    if (FormatName='\underline') and (N.Children.Count=1) and (NativeBoxDepth<16) then begin
      EndDisplay;
      Inc(NativeBoxDepth);
      try Decoration:=HorizontalBox(TMathNode(N.Children[0]),False);
      finally Dec(NativeBoxDepth); end;
      Append(BarBox(Decoration,N.ID,False,True)); Exit;
    end;
    if ((N.Kind=mkGroup) and ((Pos('\footnote',N.Prefix)=1) or (Pos('\marginpar',N.Prefix)=1))) or
      ((N.Kind=mkTextCommand) and (Pos('\footnotemark',N.Text)=1)) then begin
      S:=N.Prefix; if N.Kind=mkTextCommand then S:=N.Text;
      P:=1; Cmd:=ReadTeXCommand(S,P); Key:=ReadTeXGroup(S,P,'[',']');
      if Key='' then begin if (Cmd='footnote') or (Cmd='footnotemark') then Inc(FootnoteNumber); Key:=IntToStr(Max(1,FootnoteNumber)); end;
      Mark:=nil;
      if (Context<>nil) and (Cmd<>'marginpar') then Mark:=Context.Mark(ContextOffset+N.SourceStart);
      if (Mark<>nil) and ((Mark.Counter='footnote') or (Mark.Counter='mpfootnote')) then Key:=Mark.Number;
      if (Cmd<>'footnotetext') and (Cmd<>'marginpar') then begin
        Decoration:=NoteMarker(Key,N.ID,FTextStyle.Points,(Mark<>nil) and (Mark.Counter='mpfootnote')); Append(Decoration);
      end;
      if N.Children.Count>0 then begin
        { Expanded macro trees are temporary. Retain rendered boxes, never a
          node that will be released before the paragraph footer is laid out. }
        I:=Length(Footnotes); SetLength(Footnotes,I+1); Footnotes[I].Number:=Key;
        Footnotes[I].Marginal:=Cmd='marginpar';
        Footnotes[I].LocalNote:=(Mark<>nil) and (Mark.Counter='mpfootnote');
        if Footnotes[I].Marginal then begin
          Decoration:=TDraftBox.Create; Decoration.Nonbreaking:=True; Append(Decoration); Footnotes[I].Anchor:=Decoration;
          MarginPage:=1; if Context<>nil then MarginPage:=StrToIntDef(Context.NativePage(ContextOffset+MathSourceOffset(N)),1);
          DocumentMarginNote(HeadingContext,MarginPage,MarginWidth,MarginSep,MarginPush,MarginLeft);
          MarginEm:=FPointPixels;
          Footnotes[I].Box:=BuildNote(TMathNode(N.Children.Last),Round(MarginWidth*MarginEm),True);
          Footnotes[I].Box.MarginAnchor:=Decoration;
          if MarginLeft then Footnotes[I].Box.X:=10-Round((MarginSep+MarginWidth)*MarginEm)
          else Footnotes[I].Box.X:=Width-10+Round(MarginSep*MarginEm);
        end else Footnotes[I].Box:=BuildNote(TMathNode(N.Children.Last));
      end;
      Exit;
    end;
    if N.Kind=mkDiagram then begin
      Horizontal:=ExplicitHorizontal or (FRoot.Children.Count>LineStart);
      EndDisplay; NewLine; Decoration:=DiagramBox(N,Size,Width-20-LeftIndent);
      Decoration.X:=Max(10+LeftIndent,(Width-Decoration.W) div 2); Decoration.Y:=Y;
      Key:=MathEnvironmentName(N);
      if (Key='xy') or (Key='xymatrix') then begin
        { xy.tex's xynomath emits an hbox without leavevmode. In vertical
          mode, center's paragraph glue therefore does not center it. }
        if not Horizontal or (TextAlign.Mode in [paJustified,paRaggedRight]) then Decoration.X:=10+LeftIndent
        else if TextAlign.Mode=paRaggedLeft then Decoration.X:=Max(10+LeftIndent,Width-10-Decoration.W);
      end;
      FRoot.Children.Add(Decoration); Inc(Y,Decoration.H+6); LineStart:=FRoot.Children.Count;
      X:=10+LeftIndent; PreviousBaseline:=-1; PreviousDepth:=0; LastWasSpace:=True; Exit;
    end;
    if N.Kind in [mkDefinition,mkUnknownCommand,mkComment] then begin
      if N.SourceEditing then begin Append(DefinitionBox(N,Size,Width-20-LeftIndent)); Exit; end;
      if (N.Kind=mkComment) and HideEditingMarks then Exit;
      EndDisplay;
      P:=1; Cmd:=ReadTeXCommand(N.TeX,P);
      if (N.Kind=mkUnknownCommand) and IsTextStyleSwitch(Cmd) then begin
        if not HideEditingMarks and ((FExpansionDepth=0) or (N.PreviewOrigin<>nil)) then
          Append(DefinitionBox(N,Size,Width-20-LeftIndent));
        ApplyDeclaration(N.TeX); Exit;
      end;
      Decoration:=nil;
      if not HideEditingMarks or (N.Kind=mkUnknownCommand) then Decoration:=DefinitionBox(N,Size,Width-20-LeftIndent);
      if (Decoration<>nil) and (N.Kind=mkComment) and (Trim(Copy(N.TeX,2,MaxInt))='') then begin
        { An empty end-of-line comment suppresses whitespace in TeX. Keep its
          marker in the preceding gap without shifting adjacent minipages. }
        LinkBox:=TDraftBox.Create; LinkBox.Nonbreaking:=True;
        Decoration.X:=-Decoration.W; Decoration.Y:=-Decoration.Baseline;
        LinkBox.Children.Add(Decoration); Decoration:=LinkBox;
      end;
      if PageLayout and (N.Kind=mkUnknownCommand) and (Decoration<>nil) and
        Decoration.CodeBackground and not Decoration.DiagramContent and (Decoration.Children.Count>1) then begin
        NewLine; Decoration.X:=10+LeftIndent; Decoration.Y:=Y; Inc(Y,Decoration.H);
        AppendListing(Decoration); LineStart:=FRoot.Children.Count;
        X:=10+LeftIndent; PreviousBaseline:=-1; PreviousDepth:=0; LastWasSpace:=True;
      end else if Decoration<>nil then Append(Decoration);
      { Drawing and verbatim environments own their local declarations. }
      if (N.Kind=mkComment) or ((N.Kind=mkUnknownCommand) and (Cmd='begin')) then Exit;
      if (Macros<>nil) and Macros.Sections.Enabled then begin
        Sections:=Macros.Sections; FStyles.Apply(N.TeX,False,@Sections);
      end else FStyles.Apply(N.TeX);
      if (Macros=nil) or not Macros.Sections.Enabled then ApplySectionCommand(Sections,N.TeX);
      if N.Kind=mkUnknownCommand then Exit;
      if Macros<>nil then Macros.ApplyDefinition(N.TeX,MacroScopes);
      Exit;
    end;
    if (N.Kind=mkCommand) and (N.Text='\label') then begin
      if HideEditingMarks then Exit;
      Decoration:=LabelBox(N,Max(7,Round(Size*0.8))); Decoration.Anchored:=False; Append(Decoration); Exit;
    end;
    if (N.Kind in [mkCommand,mkTextCommand]) and (N.Text<>'\ ') and (N.Text<>'\space') then
      if ReadHorizontalSpace(N.TeX,Space,TeXEngine,RegistryLengths(Macros)) then begin
        if (Space.Kind=skKern) and (N.Kind=mkCommand) and not (ParagraphOpen or ExplicitHorizontal or HboxLayout or TableCellLayout) and
           (LineStart=FRoot.Children.Count) and (Copy(N.Text,1,5)='\kern') then begin
          AddVerticalSpace(N,Size,Space,True); Exit;
        end;
        EndDisplay; Reflow:=True; Append(HorizontalSpaceBox(N,Size,Space,False)); LastWasSpace:=False; Exit;
      end;
    if N.Kind=mkCommand then begin
      P:=1; Cmd:=ReadTeXCommand(N.Text,P);
      FontSwitch:=nil; if Macros<>nil then FontSwitch:=Macros.Find(Cmd);
      if ReadParagraphAlignment(Cmd,Alignment) and UsesStandardDefinition(FontSwitch) then begin
        SetAlignment(Alignment); Reflow:=True; Exit;
      end;
      if LayoutCommand then Exit;
      if ReadPenaltySetting(N.Text,Cmd,P,PenaltyKind,Penalty) and UsesStandardDefinition(FontSwitch) then begin
        SetParagraphPenalty(TextAlign,PenaltyKind,Penalty,Cmd,FTextStyle.Points);
        if (Cmd='sloppy') or (Cmd='fussy') then begin
          CopyParagraphLength(FTextStyle.Lengths,TextAlign.Lengths,llEmergencyStretch);
          Declaration:=True;
        end;
        Exit;
      end;
      if ReadBreakPenalty(N.Text,Cmd,P,Penalty,PenaltyMode) and UsesStandardDefinition(FontSwitch) then begin
        Horizontal:=ExplicitHorizontal or (FRoot.Children.Count>LineStart);
        if (PenaltyMode=pmVertical) or ((PenaltyMode=pmCurrent) and not Horizontal) then
          AddPageAdjustment(N,Size,Penalty,Horizontal)
        else begin
          BreakKind:=lbPenalty;
          if (Cmd='linebreak') or (Cmd='nolinebreak') then BreakKind:=lbRestoreSkip;
          AppendLineBreak(N,Size,Penalty,BreakKind);
        end;
        Exit;
      end;
      if (FontSwitch<>nil) and (FontSwitch.PreviewAdapter='fontswitch') then begin
        if not HideEditingMarks then Append(DefinitionBox(N,Size,Width-20-LeftIndent));
        ApplyDeclaration(FontSwitch.Body); Exit;
      end;
      SkipExplicitIndent:=False;
      if (Cmd='indent') or (Cmd='noindent') then begin
        SkipExplicitIndent:=SuppressNextIndent and not ParagraphOpen;
        if not ParagraphOpen then ParagraphIndent:=0;
        StartParagraph; IndentPending:=False;
      end;
      if Cmd='par' then begin
        if not HboxLayout then begin NewLine; IndentPending:=True; end;
        Exit;
      end;
      if N.SectionChange and SectionControl(Cmd) then begin
        EndDisplay; NewLine;
        if (Macros<>nil) and Macros.Sections.Enabled then Macros.ApplySectionControl(Cmd,MacroScopes)
        else ApplySectionCommand(Sections,N.TeX);
        FStyles.Apply(N.TeX);
        if not HideEditingMarks and (Cmd='appendix') then begin
          Decoration:=Leaf('Appendix',N.ID,Max(7,Round(Size*0.8)),0);
          Decoration.Color:=clGray; Decoration.Shape:=19; Decoration.W:=Width-20-LeftIndent;
          Decoration.H:=Max(22,Decoration.H);
          Decoration.CharCount:=UTF8Length(N.Text);
          Append(Decoration); NewLine;
        end;
        Exit;
      end;
      if IsGeneratedTeXCommand(Cmd) then begin
        if (Cmd='maketitle') and (Generated=nil) then Decoration:=nil
        else Decoration:=GeneratedBox(N,Width-20);
        if Decoration<>nil then begin
          EndDisplay; NewLine; Decoration.X:=10; Decoration.Y:=Y; FRoot.Children.Add(Decoration);
          Inc(Y,Decoration.H); LineStart:=FRoot.Children.Count; Exit;
        end;
        if Cmd='maketitle' then begin
          EndDisplay; NewLine; Decoration:=TitleBox(N,Size,Width-20); FTitle:=Decoration;
          Decoration.X:=10; Decoration.Y:=Y; FRoot.Children.Add(Decoration);
          Inc(Y,Decoration.H); PreviousDepth:=Decoration.InkBelow; PreviousBaseline:=Y-PreviousDepth;
          EndPageText(FRoot.Children.Count-1,Y,PreviousDepth);
          LineStart:=FRoot.Children.Count; Exit;
        end;
        EndDisplay; NewLine; Decoration:=TDraftBox.Create; Decoration.ID:=N.ID;
        Decoration.CharCount:=UTF8Length(N.Text); Decoration.W:=Width-20; Decoration.Baseline:=Round(MeasureEm(Size));
        case Cmd of
          'tableofcontents':S:=FStyles.Name('contentsname','Contents');
          'listoffigures':S:=FStyles.Name('listfigurename','List of Figures');
          'listoftables':S:=FStyles.Name('listtablename','List of Tables');
          else S:=FStyles.BibliographyTitle;
        end;
        LinkBox:=Leaf(S,-1,Size,0); Decoration.Children.Add(LinkBox); Decoration.H:=LinkBox.H+8;
        Decoration.X:=10; Decoration.Y:=Y; FRoot.Children.Add(Decoration); Inc(Y,Decoration.H);
        LineStart:=FRoot.Children.Count; Exit;
      end;
      if IsTeXInputCommand(Cmd) then begin
        S:=ReadTeXInput(N.Text,Cmd,P).Target;
        Decoration:=Leaf('['+Cmd+': '+S+']',N.ID,Size,0); Decoration.Shape:=12; Decoration.Color:=clGray;
        Decoration.CharCount:=UTF8Length(N.Text); Append(Decoration); Exit;
      end;
      if ReadVerticalSkip(N.Text,Cmd,P,Space,TeXEngine,RegistryLengths(Macros)) and UsesStandardDefinition(FontSwitch) then begin
        AddVerticalSpace(N,Size,Space,(Cmd<>'vspace') and (Cmd[1]='v')); Exit;
      end;
      Decoration:=TextAccentBox(N,Size);
      if Decoration<>nil then begin EndDisplay; Append(Decoration); Exit; end;
      Decoration:=PackageGlyphBox(N,Size);
      if Decoration<>nil then begin EndDisplay; Append(Decoration); Exit; end;
      Decoration:=NativeBox(N,Size);
      if Decoration<>nil then begin
        if (Cmd='indent') and SkipExplicitIndent then begin
          Decoration.W:=0;
          for I:=0 to High(Decoration.Stops) do Decoration.Stops[I]:=0;
        end;
        if IsPrimitiveBox(Cmd) and not (ExplicitHorizontal or ParagraphOpen or HboxLayout or TableCellLayout) and
           (LineStart=FRoot.Children.Count) then begin
          { A box in vertical mode goes straight onto the list. TeX uses
            the same interline glue as it does between lines of a paragraph. }
          EndDisplay;
          if PreviousBaseline>=0 then Inc(Y,Round(InterlineGlue(TextInterlineSpacing(FTextStyle,FPointPixels),
            PreviousDepth,Decoration.Baseline)));
          Decoration.X:=10+LeftIndent; Decoration.Y:=Y;
          PreviousBaseline:=Y+Decoration.Baseline; PreviousDepth:=Decoration.H-Decoration.Baseline;
          if FVerticalBox then FRoot.W:=Max(FRoot.W,Decoration.W);
          FRoot.Children.Add(Decoration);
          Inc(Y,Decoration.H); LineStart:=FRoot.Children.Count; Exit;
        end;
        if Cmd='hrule' then begin
          if FVerticalBox then FRoot.W:=Max(FRoot.W,Decoration.W);
          EndDisplay; NewLine; Decoration.X:=10+LeftIndent; Decoration.Y:=Y;
          FRoot.Children.Add(Decoration); Inc(Y,Decoration.H); LineStart:=FRoot.Children.Count;
          PreviousBaseline:=-1; PreviousDepth:=0; Exit;
        end;
        EndDisplay; Append(Decoration);
        if (Cmd='indent') or (Cmd='noindent') then LastWasSpace:=True;
        Exit;
      end;
      Decoration:=PackageBox(N,Size);
      if Decoration<>nil then begin EndDisplay; Append(Decoration); Exit; end;
    end;
    if N.Kind in [mkCommand,mkEnvironment] then begin
      Expanded:=ExpandCommand(N,False);
      if Expanded<>nil then begin
        Inc(FExpansionDepth);
        try Walk(Expanded,Size); finally Dec(FExpansionDepth); Expanded.Free; end;
        Exit;
      end;
    end;
    if N.Kind=mkEnvironment then EndDisplay;
    if (N.Kind=mkEnvironment) and (N.Text='adjustbox') then begin
      NewLine; Decoration:=NativeBox(N,Size);
      if Decoration=nil then Decoration:=DefinitionBox(N,Size,Width-20-LeftIndent);
      Append(Decoration); NewLine; Exit;
    end;
    if (N.Kind=mkEnvironment) and ((N.Text='multicols') or (N.Text='multicols*')) then begin
      EndDisplay; NewLine;
      if N.Children.Count>1 then begin Walk(TMathNode(N.Children[0]),Size); NewLine; end;
      Decoration:=MultipleColumns(N,Size,Max(1,Width-20-LeftIndent-RightIndent),EnvironmentSpace,J);
      VerticalSkip(EnvironmentSpace);
      if PreviousBaseline>=0 then
        Y:=PreviousBaseline+Round(TextBaselineDistance(FTextStyle,PreviousDepth/FPointPixels,
          Decoration.Baseline/FPointPixels)*FPointPixels)-Decoration.Baseline;
      Decoration.X:=10+LeftIndent; Decoration.Y:=Y; FColumnMeasure.Top:=Y;
      if PageLayout then BeginPageText(FRoot.Children.Count,TextInterlineSpacing(FTextStyle,FPointPixels),False);
      Inc(Y,Decoration.H); AppendBlock(Decoration); PreviousBaseline:=Y-J; PreviousDepth:=J;
      VerticalGlue:=0; VerticalSkip(EnvironmentSpace);
      EndPageText(FRoot.Children.Count-1,Y,J);
      LineStart:=FRoot.Children.Count; X:=10+LeftIndent; LastWasSpace:=True; IndentPending:=True; Exit;
    end;
    if (N.Kind=mkEnvironment) and (N.Text='minipage') then begin
      Decoration:=EnvironmentBox(N,Size,Width-20-LeftIndent-RightIndent);
      Append(Decoration); Exit;
    end;
    if (N.Kind=mkEnvironment) and ((N.Text='wrapfigure') or (N.Text='wraptable')) then begin
      NewLine; P:=7; ReadTeXGroup(N.Prefix,P,'{','}'); ReadTeXGroup(N.Prefix,P,'[',']');
      Key:=ReadTeXGroup(N.Prefix,P,'{','}'); ReadTeXGroup(N.Prefix,P,'[',']');
      S:=ReadTeXGroup(N.Prefix,P,'{','}');
      J:=DraftDimension(S,MeasureEm(Size),Width-20,(Width-20) div 3,MeasureEm(Size)/DocumentFontSize);
      Decoration:=EnvironmentBox(N,Size,EnsureRange(J,80,Max(80,Width-60)));
      if not HideEditingMarks then begin
        LinkBox:=EditingCaption(N.Text); LinkBox.X:=10; LinkBox.Y:=Decoration.H;
        Decoration.Children.Add(LinkBox); Inc(Decoration.H,LinkBox.H+4);
      end;
      Decoration.X:=10+LeftIndent;
      if (Key='r') or (Key='R') or (Key='o') or (Key='O') then Decoration.X:=Width-10-Decoration.W;
      Decoration.Y:=Y; FRoot.Children.Add(Decoration); WrapBottom:=Y+Decoration.H+Round(MeasureEm(Size)*0.4);
      WrapLeft:=0; WrapRight:=0; J:=Decoration.W+Round(MeasureEm(Size));
      if Decoration.X=10+LeftIndent then WrapLeft:=J else WrapRight:=J;
      LineStart:=FRoot.Children.Count; X:=10+LeftIndent+WrapLeft; LastWasSpace:=True;
      PreviousBaseline:=-1; PreviousDepth:=0; Reflow:=True; Exit;
    end;
    if (N.Kind=mkEnvironment) and (N.Text='tcolorbox') then begin
      NewLine; Decoration:=EnvironmentBox(N,Size,Width-20-LeftIndent-RightIndent);
      Decoration.X:=10+LeftIndent; Decoration.Y:=Y; FRoot.Children.Add(Decoration); Inc(Y,Decoration.H);
      LineStart:=FRoot.Children.Count; X:=10+LeftIndent; LastWasSpace:=True;
      PreviousBaseline:=-1; PreviousDepth:=0; Exit;
    end;
    if (N.Kind=mkEnvironment) and FloatEnvironment(N.Text) then begin
      NewLine; SetAlignment(paJustified);
      for I:=0 to N.Children.Count-1 do if TMathNode(N.Children[I]).Kind<>mkOptional then Walk(TMathNode(N.Children[I]),Size);
      NewLine; Exit;
    end;
    if N.Kind=mkTable then begin
      if HboxLayout and (N.Text<>'longtable') then begin
        Append(TableBox(N,Size,TableBefore,TableAfter)); Exit;
      end;
      EndDisplay; NewLine; Decoration:=TableBox(N,Size,TableBefore,TableAfter);
      if N.Text='longtable' then begin
        Inc(Decoration.X,10);
        if PageLayout then BeginPageText(FRoot.Children.Count,Default(TInterlineSpacing),True);
        if TableBefore<0 then Inc(Y,TableBefore) else VerticalSkip(TableBefore);
      end else case TextAlign.Mode of
        paCentered:Decoration.X:=Max(10,(Width-Decoration.W) div 2);
        paRaggedLeft:Decoration.X:=Max(10,Width-10-Decoration.W);
        else Decoration.X:=10+LeftIndent;
      end;
      Decoration.Y:=Y; Inc(Y,Decoration.H);
      AppendBlock(Decoration);
      VerticalGlue:=0;
      if TableAfter<0 then Inc(Y,TableAfter) else if TableAfter>0 then VerticalSkip(TableAfter);
      LineStart:=FRoot.Children.Count; X:=10+LeftIndent; LastWasSpace:=True;
      PreviousBaseline:=-1; PreviousDepth:=0; Exit;
    end;
    if (N.Kind=mkGroup) and (Pos('\caption',N.Prefix)=1) then begin
      NewLine; Inc(Y,Round(FPointPixels*10)); CaptionFlow:=True;
      CaptionFirst:=FRoot.Children.Count; CaptionY:=Y; SetAlignment(paJustified);
      if (Pos('\caption*',N.Prefix)<>1) and (Pos('\captionof*',N.Prefix)<>1) then begin
        Mark:=nil; if Context<>nil then Mark:=Context.Mark(ContextOffset+N.SourceStart);
        S:='Caption'; if Mark<>nil then S:=FStyles.Caption(Mark.Counter,Mark.Number);
        Append(Leaf(S+': ',-1,Size,0));
      end;
      for I:=0 to N.Children.Count-1 do Walk(TMathNode(N.Children[I]),Size);
      NewLine; CaptionX:=0; J:=0;
      for I:=CaptionFirst to FRoot.Children.Count-1 do begin
        Decoration:=TDraftBox(FRoot.Children[I]); CaptionX:=Max(CaptionX,Decoration.X+Decoration.W);
        if I=CaptionFirst then CaptionY:=Decoration.Y+Decoration.Baseline;
        if Abs(Decoration.Y+Decoration.Baseline-CaptionY)>2 then J:=1;
      end;
      if J=0 then FRoot.OffsetChildren(Max(0,(Width-CaptionX-10) div 2),0,CaptionFirst);
      CaptionFlow:=False; PreviousBaseline:=-1; PreviousDepth:=0; Exit;
    end;
    if N.Kind=mkVerbatim then begin
      EndDisplay; NewLine; EnvironmentSpace:=EnvironmentSkip(N); VerticalSkip(EnvironmentSpace);
      Decoration:=VerbatimBox(N,Size,LastCodeBaseline); Em:=FPointPixels;
      Decoration.X:=10+LeftIndent; Decoration.Y:=Y;
      if PreviousBaseline>=0 then Decoration.Y:=PreviousBaseline+
        Round(TextBaselineDistance(FTextStyle,PreviousDepth/Em,(Decoration.Baseline-InkTop(Decoration))/Em)*Em)-Decoration.Baseline;
      PreviousBaseline:=Decoration.Y+LastCodeBaseline;
      PreviousDepth:=Max(0,Decoration.Y+InkBottom(Decoration)-PreviousBaseline);
      AppendListing(Decoration); VerticalGlue:=0;
      Y:=PreviousBaseline+PreviousDepth; VerticalSkip(EnvironmentSpace);
      LineStart:=FRoot.Children.Count; X:=10+LeftIndent; LastWasSpace:=True; Exit;
    end;
    if (N.Kind=mkEnvironment) and ((N.Text='center') or (N.Text='flushleft') or (N.Text='flushright')) then begin
      EndDisplay; NewLine; EnvironmentSpace:=EnvironmentSkip(N); VerticalSkip(EnvironmentSpace); Inc(AlignDepth);
      if N.Text='center' then SetAlignment(paCentered)
      else if N.Text='flushright' then SetAlignment(paRaggedLeft) else SetAlignment(paRaggedRight);
      for I:=0 to N.Children.Count-1 do Walk(TMathNode(N.Children[I]),Size);
      NewLine; VerticalSkip(EnvironmentSpace); Dec(AlignDepth); Exit;
    end;
    if (N.Kind=mkEnvironment) and ((N.Text='quote') or (N.Text='quotation') or (N.Text='verse')) then begin
      QuotedText; Exit;
    end;
    if (N.Kind=mkEnvironment) and (N.Text='description') then begin DescriptionList; Exit; end;
    Bibliography:=(N.Kind=mkEnvironment) and (N.Text='thebibliography');
    if (N.Kind=mkEnvironment) and ((N.Text='itemize') or (N.Text='enumerate') or Bibliography) then begin
      EndDisplay; NewLine; ListMetrics(EnvironmentSpace,ListIndent);
      if Bibliography then BibliographyHeading
      else if (Macros<>nil) and Macros.Presentation then begin
        ListIndent:=Round(2*MeasureEm(Size));
        if ListDepth=0 then begin EnvironmentSpace:=Round(3*FPointPixels); BetweenPoints:=3; end
        else begin EnvironmentSpace:=Round(2*FPointPixels); BetweenPoints:=0; end;
      end;
      VerticalSkip(EnvironmentSpace);
      Ordered:=(N.Text='enumerate') or Bibliography; HasItem:=False;
      if Bibliography then Cmd:='\bibitem'
      else begin
        Cmd:='\item';
        if not ListOptions.HasLabel then ListOptions.LabelText:=ListLabelTemplate(Ordered,ListLevels[Ordered],Macros);
        Inc(ListLevels[Ordered]);
      end;
      SavedIndent:=LeftIndent; Inc(LeftIndent,ListIndent); ItemNumber:=ListOptions.Start-1; EnterList;
      for I:=0 to N.Children.Count-1 do begin
        Child:=TMathNode(N.Children[I]); if Child.Kind=mkOptional then Continue;
        for J:=0 to Child.Children.Count-1 do begin
          Key:=MathPreviewNode(TMathNode(Child.Children[J])).Prefix;
          if Pos(Cmd,Key)<>1 then Continue;
          NewLine; if HasItem then VerticalSkip(Round(BetweenPoints*FPointPixels));
          P:=Length(Cmd)+1; if (Macros<>nil) and Macros.Presentation then ReadBeamerOverlay(Key,P);
          SkipTeXSpace(Key,P); HasLabel:=Copy(Key,P,1)='[';
          if Bibliography then begin
            ReadBibItem(Key,P,S,@ItemNumber); S:='['+S+']';
          end else if HasLabel then S:=ReadTeXGroup(Key,P,'[',']')
          else begin
            Mark:=nil;
            if Ordered and (Context<>nil) then
              Mark:=Context.Mark(ContextOffset+TMathNode(Child.Children[J]).SourceStart);
            if ItemNumber<MaxInt then Inc(ItemNumber);
            if (Mark<>nil) and (Mark.Counter='item') then S:=Mark.Number
            else S:=NativeListLabel(ListOptions.LabelText,ItemNumber);
          end;
          Decoration:=Leaf(S,-1,Size,0);
          if (Macros<>nil) and Macros.Presentation then begin
            Decoration.Color:=PresentationTheme.Color('item');
            if not Ordered and not (HasLabel or ListOptions.HasLabel) then begin
              Index:=ChooseTeXGlyph('math-symbol-'+IntToStr(MathFontPoints(0))+'-blacktriangleright');
              if Index>=0 then begin
                Decoration.Free; Decoration:=MathGlyphBox(Index,-1,Size,0);
                Inc(Decoration.Baseline,Round(1.25*FPointPixels));
              end;
              Decoration.Color:=PresentationTheme.Color('itemize item');
            end;
          end;
          if FBeamerProjection<>nil then begin
            ItemState:=FBeamerProjection.State(TMathNode(Child.Children[J]));
            Decoration.Covered:=ItemState.Visibility<>bvVisible;
            if ItemState.Alert then Decoration.Color:=PresentationTheme.Color('alerted text');
          end;
          ListLabel(Decoration); HasItem:=True;
          Walk(TMathNode(Child.Children[J]),Size); NewLine;
        end;
      end;
      if not Bibliography then Dec(ListLevels[Ordered]);
      LeaveList; VerticalSkip(EnvironmentSpace); LeftIndent:=SavedIndent; X:=10+LeftIndent; Exit;
    end;
    if (N.Kind=mkEnvironment) and (N.Text='abstract') then begin
      EndDisplay; NewLine; SavedIndent:=LeftIndent; OldRight:=RightIndent;
      OldFont:=FDefaultFont; OldStyle:=FDefaultStyle; OldHeight:=FDefaultHeight;
      VerticalSkip(EnvironmentSkip(N)); ApplyDeclaration('\small');
      SetAlignment(paCentered); FDefaultStyle:=[fsBold];
      S:='Abstract'; FontSwitch:=nil; if Macros<>nil then FontSwitch:=Macros.Find('abstractname');
      if (FontSwitch<>nil) and FontSwitch.Expandable and (FontSwitch.ArgCount=0) then S:=FontSwitch.Body;
      Append(Leaf(S,-1,Size,0)); NewLine; FDefaultStyle:=[]; SetAlignment(paJustified);
      Inc(LeftIndent,Round(2.5*MeasureEm(Size))); Inc(RightIndent,Round(2.5*MeasureEm(Size)));
      X:=10+LeftIndent; VerticalSkip(Round(0.5*MeasureEm(Size))); IndentPending:=True;
      for I:=0 to N.Children.Count-1 do Walk(TMathNode(N.Children[I]),Size);
      NewLine; LeftIndent:=SavedIndent; RightIndent:=OldRight;
      VerticalSkip(EnvironmentSkip(N)); X:=10+LeftIndent; Declaration:=False;
      FDefaultFont:=OldFont; FDefaultStyle:=OldStyle; FDefaultHeight:=OldHeight; Exit;
    end;
    if (N.Kind=mkEnvironment) and (Context<>nil) then
    begin
      Info:=Context.Theorem(N.Text);
      if (Info<>nil) or (N.Text='proof') then
      begin
        EndDisplay; NewLine; EnvironmentSpace:=EnvironmentSkip(N,nil,nil,Info); VerticalSkip(EnvironmentSpace); IndentPending:=False; SetAlignment(paJustified);
        Mark:=Context.Mark(ContextOffset+N.SourceStart);
        if PageLayout and (EnvironmentDepth=1) then
          BeginPageText(FRoot.Children.Count,TextInterlineSpacing(FTextStyle,FPointPixels),SuppressInterline);
        OldStyle:=FDefaultStyle; OldHeight:=FDefaultHeight;
        if (N.Text='proof') or ((Info<>nil) and (Info.Style='remark')) then FDefaultStyle:=[fsItalic] else FDefaultStyle:=[fsBold];
        S:=N.Text; if Mark<>nil then begin S:=Mark.Title; if Mark.Number<>'' then S:=S+' '+Mark.Number;  end;
        Append(Leaf(S, -1,Size,0)); FDefaultStyle:=[];
        for I:=0 to N.Children.Count-1 do begin
          Child:=TMathNode(N.Children[I]); if Child.Kind<>mkOptional then Continue;
          Append(Leaf(' (',-1,Size,0));
          if Child.Children.Count>0 then begin
            if TMathNode(Child.Children[0]).TeX<>'' then Walk(TMathNode(Child.Children[0]),Size)
            else begin
              Decoration:=Leaf('title',TMathNode(Child.Children[0]).ID,Size,0); Decoration.Color:=clGray;
              Decoration.CharCount:=0; SetLength(Decoration.Stops,1); Append(Decoration);
            end;
          end;
          Append(Leaf(')',-1,Size,0));
        end;
        Append(Leaf('. ', -1,Size,0));
        if (Info<>nil) and (Info.Style='plain') then FDefaultStyle:=[fsItalic];
        for I:=0 to N.Children.Count-1 do if TMathNode(N.Children[I]).Kind<>mkOptional then Walk(TMathNode(N.Children[I]),Size);
        if N.Text='proof' then begin Decoration:=Leaf('□',-1,Size,0); X:=Max(X,Width-Decoration.W-10); Append(Decoration); end;
        FDefaultStyle:=OldStyle; FDefaultHeight:=OldHeight; NewLine; VerticalSkip(EnvironmentSpace);
        if PageLayout and (EnvironmentDepth=1) then EndPageText(FRoot.Children.Count-1,Y,PreviousDepth);
        Exit;
      end;
    end;
    if (N.Kind in [mkTextCommand,mkRaw]) and (Copy(N.Text,1,1)='\') then
    begin
      P:=1; Cmd:=ReadTeXCommand(N.Text,P);
      if IsTextStyleSwitch(Cmd) then begin
        ApplyDeclaration(N.Text); Exit;
      end;
      if (Cmd='label') then Exit;
      if Cmd='bibliographystyle' then Exit;
      if IsCitationCommand(Cmd) or (Cmd='bibliography') then begin
        EndDisplay;
        if ReadCitation(N.Text,Citation) then begin
          if Context<>nil then S:=Context.CitationText(Citation) else S:='['+Citation.Keys+']';
        end else if Cmd='bibliography' then begin NewLine; S:='Bibliography: '+ReadTeXGroup(N.Text,P,'{','}'); end
        else S:='[?]';
        Decoration:=Leaf(S,N.ID,Size,0); Decoration.CharCount:=UTF8Length(N.Text);
        SetLength(Decoration.Stops,Decoration.CharCount+1); Decoration.Stops[0]:=0;
        for I:=1 to Decoration.CharCount do Decoration.Stops[I]:=Decoration.W;
        Append(Decoration); if Cmd='bibliography' then NewLine; Exit;
      end;
      if Cmd='leavevmode' then begin
        if SuppressNextIndent then IndentPending:=False;
        StartParagraph; ExplicitHorizontal:=True; Exit;
      end;
      if Cmd='nointerlineskip' then begin
        PreviousBaseline:=-1; SuppressInterline:=True; Exit;
      end;
      if Cmd='includegraphics' then begin Append(FigureBox(N,Size)); Exit; end;
      if Cmd='includepdf' then begin
        EndDisplay; NewLine;
        Decoration:=PDFPagesBox(N,Size);
        if PageLayout and (Decoration.Children.Count>0) then begin
          { Each included sheet is a separate pagination line. Keep the PDF
            vector surfaces shared; never rasterize a whole multi-page strip. }
          for I:=0 to Decoration.Children.Count-1 do begin
            LinkBox:=TDraftBox(Decoration.Children.Transfer(I,FRoot.Children));
            LinkBox.X:=10; LinkBox.Y:=Y; Inc(Y,LinkBox.H);
          end;
          Decoration.Free;
          LineStart:=FRoot.Children.Count; X:=10; LastWasSpace:=True;
          PreviousBaseline:=-1; PreviousDepth:=0; Exit;
        end;
        Decoration.X:=10+LeftIndent;
        if TextAlign.Mode=paCentered then Decoration.X:=Max(10,(Width-Decoration.W) div 2);
        Decoration.Y:=Y; FRoot.Children.Add(Decoration); Inc(Y,Decoration.H+3);
        LineStart:=FRoot.Children.Count; X:=10+LeftIndent; LastWasSpace:=True;
        PreviousBaseline:=-1; PreviousDepth:=0; Exit;
      end;
      if Cmd='par' then begin
        BreakMarker(N,Size);
        ParagraphBreak; Exit;
      end;
      if ((Cmd='\') or (Cmd='newline')) and ReadTextLineBreak(N.Text,Cmd,P,Space,KeepNext,RegistryLengths(Macros)) then begin
        BreakKind:=lbFill;
        if (Cmd='\') and ((TextAlign.Mode<>paJustified) or
          ListParagraph.Verse) then BreakKind:=lbParagraph;
        LineGlue:=ParagraphGlue(Space,FTextStyle,Directory);
        AppendLineBreak(N,Size,-10000,BreakKind,Round(LineGlue.Width*FPointPixels),KeepNext);
        if (BreakKind=lbParagraph) and ListParagraph.Verse then IndentPending:=True;
        Exit;
      end;
      if (Cmd='newpage') or (Cmd='clearpage') or (Cmd='twocolumn') or (Cmd='onecolumn') then begin
        EndDisplay; NewLine; Penalty:=PageClearPenalty;
        if Cmd='newpage' then Penalty:=PageEjectPenalty;
        AddPageAdjustment(N,Size,Penalty,False); IndentPending:=True; Exit;
      end;
      if IsLabelReference(Cmd) then
      begin
        EndDisplay;
        Key:=ReadReferenceKeys(N.Text,Cmd,P); S:='??';
        if Context<>nil then S:=Context.ReferenceText(Key,Cmd);
        Decoration:=Leaf(S,N.ID,Size,0); Decoration.CharCount:=UTF8Length(N.Text);
        SetLength(Decoration.Stops,Decoration.CharCount+1); Decoration.Stops[0]:=0;
        for I:=1 to Decoration.CharCount do Decoration.Stops[I]:=Decoration.W;
        Append(Decoration); Exit;
      end;
    end;
    if InlineLiteralGroup(N) and (N.Children.Count=1) then begin
      EndDisplay; Append(InlineCodeBox(N,Size)); Exit;
    end;
    if N.Kind=mkFormula then
    begin
      SpaceFactor:=1000;
      if (NextRun<Length(FInlineRuns)) and RestoreInlineRun(FInlineRuns[NextRun],N,Size) then begin
        Inc(NextRun); Exit;
      end;
      LastLineRight:=10;
      if not IsInlineFormula(N) then begin
        EndDisplay; NewLine(False);
        { A display occupies three lines. TeX uses the middle line for
          displaywidth and displayindent, then resumes the same paragraph. }
        Display:=LineMeasure(Shape,ParagraphLines+1,Width-20-LeftIndent-RightIndent,FPointPixels);
        FMathWidth:=Max(1,Round(Display.Width)); Inc(ParagraphLines,3);
        for I:=FRoot.Children.Count-1 downto 0 do begin
          Decoration:=TDraftBox(FRoot.Children[I]);
          if Decoration.Text='' then Continue;
          if Decoration.Y+Decoration.Baseline<PreviousBaseline-2 then Break;
          LastLineRight:=Max(LastLineRight,Decoration.X+Decoration.W);
        end;
      end;
      Decoration:=FormulaBox(N,Size,TextAlign.Penalties[ppDisplay],@DisplayStart);
      FormulaEnvironmentCaptions(Decoration,N);
      if not IsInlineFormula(N) then
      begin
        AMSDisplay:=EquationKind(MathEnvironmentName(N)) in GridEquations;
        Em:=FPointPixels;
        Decoration.X:=10+LeftIndent+Round(Display.Indent);
        Inc(DisplayStart,Decoration.X);
        Inc(Decoration.X,Max(0,(FMathWidth-Decoration.W) div 2));
        FMathWidth:=Width-20;
        ShortDisplay:=not AMSDisplay and ((LastLineRight+2*MeasureEm(Size)<DisplayStart) or
          (PageLayout and (PreviousBaseline<0) and (FRoot.Children.Count=0) and
          ((Macros=nil) or (not Macros.LeftTags and not Macros.FlushMath))));
        if (PreviousBaseline<0) and ((PageLayout and (FRoot.Children.Count=0) and not AMSDisplay) or
          ((Decoration.Children.Count>0) and (Decoration.Children[0] is TDisplayRow))) then BeginEmptyDisplay;
        TextDisplaySpacing(FTextStyle,ShortDisplay,Directory,TopPoints,BetweenPoints,RegistryLengths(Macros));
        DisplayAbove:=Round(TopPoints*Em); DisplayBelow:=Round(BetweenPoints*Em);
        if Decoration.Anchored and not Reflow then Y:=Max(Y,Decoration.Art.Anchor.Top)
        else if PreviousBaseline>=0 then Y:=PreviousBaseline+
          { TeX appends the complete display box, including its alignment
            strut. Using glyph ink here removes space between displays. }
          Round(TextBaselineDistance(FTextStyle,PreviousDepth/Em,Decoration.Baseline/Em)*Em)-Decoration.Baseline+DisplayAbove
        else Inc(Y,DisplayAbove);
        if (Decoration.Children.Count>0) and (Decoration.Children[0] is TDisplayRow) then begin
          TDisplayRow(Decoration.Children[0]).Above:=DisplayFlex(lmAboveDisplay);
          TDisplayRow(Decoration.Children.Last).Below:=DisplayFlex(lmBelowDisplay);
          if (PreviousBaseline>=0) and (FRoot.Children.Count>0) then TDraftBox(FRoot.Children.Last).KeepWithNext:=True;
        end;
        Decoration.Anchored:=False; Decoration.Y:=Y;
        VerticalGlue:=0; DisplayBottom:=Y+Decoration.H; Y:=DisplayBottom;
        AppendBlock(Decoration);
        Decoration:=TDraftBox(FRoot.Children.Last);
        PreviousBaseline:=Decoration.Y+Decoration.Baseline;
        PreviousDepth:=Max(0,Decoration.H-Decoration.Baseline);
        if PageLayout and not AMSDisplay and (EnvironmentDepth=0) then begin
          EndPageText(FRoot.Children.Count-1,DisplayBottom+DisplayBelow,PreviousDepth);
          if ShortDisplay then FTextEdges.EndShrink:=DisplayFlex(lmBelowShort).Shrink
          else FTextEdges.EndShrink:=DisplayFlex(lmBelowDisplay).Shrink;
          FTextEdges.EndShrink:=Min(FTextEdges.EndShrink,Max(0,DisplayBelow));
        end;
        AfterDisplay:=True; IndentPending:=False; SuppressNextIndent:=False;
        X:=10+LeftIndent; LineStart:=FRoot.Children.Count;
        Above:=0; Below:=0; LineBaseline:=-1; AnchorLine:=-1; LastWasSpace:=True;
        Exit;
      end;
      EndDisplay;
      I:=FRoot.Children.Count;
      AppendInlineFormula(Decoration);
      if NextRun<Length(FInlineRuns) then begin
        SaveInlineRun(FInlineRuns[NextRun],I,N,Size);
        Inc(NextRun);
      end;
      Exit;
    end;
    if N.Kind=mkProse then begin Prose(N,Size); Exit; end;
    if N.Kind=mkTextCommand then
    begin
      EndDisplay;
      Decoration:=NativeBox(N,Size);
      if Decoration<>nil then begin Append(Decoration); Exit; end;
      S:=N.Text;
      if S='\-' then begin
        Decoration:=Leaf('-',N.ID,Size,0);
        Decoration.HyphenWidth:=Decoration.LineAdvance;
        Decoration.ReleaseRun; Decoration.Text:=''; Decoration.W:=0;
        Decoration.BreakAfter:=True; Decoration.SetAtomicStops(Length(S));
        Append(Decoration); Exit;
      end;
      if (S='\@') or (S='\nocorr') or (S='\/') then begin
        if S='\@' then SpaceFactor:=1000 else if S='\/' then CorrectItalic(False);
        Decoration:=Leaf('',N.ID,Size,0); Decoration.SetAtomicStops(UTF8Length(S));
        AppendInsertion(Decoration); Exit;
      end;
      Decoration:=LogoBox(N,Size); if Decoration<>nil then begin Append(Decoration); Exit; end;
      if (S='\ ') or (S='\space') or (S='\space{}') then begin
        Decoration:=Leaf(' ',N.ID,Size,0);
        if S='\ ' then WordGlue(Decoration,1000) else WordGlue(Decoration,SpaceFactor);
        Decoration.SetAtomicStops(UTF8Length(N.Text));
        Append(Decoration); Exit;
      end;
      Decoration:=TextSymbolBox(N,Size); if Decoration<>nil then begin Append(Decoration); Exit; end;
      Append(Leaf(S,N.ID,Size,0)); Exit;
    end;
    OldFont:=FDefaultFont; OldStyle:=FDefaultStyle; OldHeight:=FDefaultHeight; OldColor:=FDefaultColor;
    Heading:=(N.Kind=mkGroup) and N.SectionChange;
    if Heading then
    begin
      EndDisplay; NewLine; IndentPending:=False; P:=1; HeadingName:=ReadTeXCommand(N.Prefix,P); SkipTeXSpace(N.Prefix,P);
      HeadingStarred:=Copy(N.Prefix,P,1)='*'; HeadingFormat:=FStyles.Heading(HeadingName,HeadingStarred);
      SavedIndent:=LeftIndent; OldRight:=RightIndent; OldHang:=HeadingHang;
      OldUppercase:=HeadingUppercase;
      WasHeading:=FInHeading;
      ApplyHeading(HeadingFormat.Format);
      FDefaultHeight:=0;
      if HeadingStyle.HasAlignment then SetAlignment(HeadingStyle.Alignment);
      Em:=FPointPixels;
      if Trim(HeadingFormat.Left)='\parindent' then
        Inc(LeftIndent,Round(OldTextStyle.Lengths.Width[llParIndent]*Em))
      else Inc(LeftIndent,Round(TeXStyleDimension(HeadingFormat.Left,HeadingStyle.Points)*Em));
      RightIndent:=Round(TeXStyleDimension(HeadingFormat.Right,HeadingStyle.Points)*Em);
      if PageLayout or (FRoot.Children.Count>0) then
        VerticalSkip(Round(Abs(TeXStyleDimension(HeadingFormat.Above,DocumentFontSize))*Em));
      PreviousBaseline:=-1; PreviousDepth:=0; X:=10+LeftIndent; HeadingHang:=0; HeadingStart:=X;
      if (HeadingFormat.Shape='runin') and (LeftIndent<>SavedIndent) then begin
        { The run-in indent belongs to the heading's first line, not to the
          following body lines. Keep it as an item when the paragraph reflows. }
        Decoration:=TDraftBox.Create; Decoration.W:=LeftIndent-SavedIndent;
        LeftIndent:=SavedIndent; X:=10+LeftIndent; Decoration.Nonbreaking:=True; Append(Decoration);
      end;
      S:='';
      if NumberedHeading(HeadingName,HeadingStarred) then begin
        if SeedSectionState then S:=FStyles.HeadingLabel(HeadingFormat.LabelCode,Sections)
        else S:=FStyles.HeadingLabel(HeadingFormat.LabelCode,Sections,Macros);
      end;
      if S<>'' then begin
        Append(Leaf(S,-1,Size,0));
        Separator:=Round(TeXStyleDimension(HeadingFormat.Separator,HeadingStyle.Points)*Em);
        if HeadingFormat.Shape='display' then begin NewLine; Inc(Y,Separator); PreviousBaseline:=-1; end
        else begin Decoration:=TDraftBox.Create; Decoration.W:=Separator; Append(Decoration); end;
      end;
      if (HeadingFormat.Shape='hang') and (TextAlign.Mode in [paJustified,paRaggedRight]) then HeadingHang:=X-HeadingStart;
      if HeadingFormat.BeforeCode<>'' then ApplyHeading(HeadingFormat.BeforeCode);
      HeadingUppercase:=Pos('\MakeUppercase',HeadingFormat.BeforeCode)>0;
      BeforeHeading:=FStyles.Text(HeadingFormat.BeforeCode,'','');
      if BeforeHeading<>'' then Append(Leaf(BeforeHeading,-1,Size,0));
      for I:=0 to N.Children.Count-1 do Walk(TMathNode(N.Children[I]),Size);
      AfterHeading:=FStyles.Text(HeadingFormat.AfterCode,'','');
      if AfterHeading<>'' then Append(Leaf(AfterHeading,-1,Size,0));
      if HeadingFormat.Shape='runin' then begin
        { @xsect removes trailing title glue, inserts the horizontal afterskip,
          then ignores source whitespace before the body. }
        if FRoot.Children.Count>LineStart then begin
          Decoration:=TDraftBox(FRoot.Children.Last);
          if (Decoration.Text<>'') and (Trim(Decoration.Text)='') and (Decoration.Shape=0) then begin
            Dec(X,Decoration.W); Decoration.W:=0;
            for I:=0 to High(Decoration.Stops) do Decoration.Stops[I]:=0;
          end;
        end;
        Decoration:=TDraftBox.Create;
        Decoration.W:=Round(Abs(TeXStyleDimension(HeadingFormat.Below,DocumentFontSize))*Em);
        Decoration.InterCharacterGlue:=True; Decoration.MathGlue:=True; Append(Decoration);
        LastWasSpace:=True; RunInPending:=True;
      end else begin
        NewLine; Separator:=Round(Max(0,TeXStyleDimension(HeadingFormat.Below,DocumentFontSize))*Em);
        VerticalSkip(Separator);
        if PageLayout and (PreviousBaseline>=0) then EndPageText(FRoot.Children.Count-1,Y,PreviousDepth)
        else begin PreviousBaseline:=-1; PreviousDepth:=0; end;
      end;
      LeftIndent:=SavedIndent; RightIndent:=OldRight; HeadingHang:=OldHang;
      HeadingUppercase:=OldUppercase;
      FInHeading:=WasHeading;
      if HeadingFormat.Shape<>'runin' then begin
        X:=10+LeftIndent; SuppressNextIndent:=not HeadingFormat.IndentAfter;
        IndentPending:=AutoIndent and not SuppressNextIndent;
      end;
      FDefaultFont:=OldFont; FDefaultStyle:=OldStyle; FDefaultHeight:=OldHeight; FDefaultColor:=OldColor; Exit;
    end;
    if (FLayout<>nil) and (Length(FLayout.Anchors)>0) and (N.Kind=mkGroup) and (FTextStyleDepth=0) and not DescriptionFlow then
    begin
      for I:=0 to FNodes.Count-1 do
      begin
        Child:=TMathNode(FNodes[I]);
        if (MathSourceOffset(Child)>=MathSourceOffset(N)) and
           (MathSourceOffset(Child)<MathSourceOffset(N)+MathSourceLength(N)-Length(N.Prefix)) then
        begin
          Index:=AnchorFor(Child.ID); if Index<0 then Continue;
          FDefaultFont:=FLayout.Anchors[Index].FontName; FDefaultStyle:=FDefaultStyle+FLayout.Anchors[Index].Style; FDefaultColor:=FLayout.Anchors[Index].Color;
          FDefaultHeight:=Max(1,Round(FLayout.Anchors[Index].FontHeight*FScale));
          Break;
        end;
      end;
    end;
    FontCommand:=(FormatName<>'') and (FormatName<>'\underline') and (FormatName<>'\textcolor') and
      (Copy(N.Prefix,1,1)='\');
    if FormatName<>'' then begin
      if (fsBold in FDefaultStyle) and (FTextStyle.Series='m') then FTextStyle.Series:='bx';
      if (fsItalic in FDefaultStyle) and (FTextStyle.Shape='n') then FTextStyle.Shape:='it';
      ApplyTextStyle(FTextStyle,N.Prefix,Directory);
      UseTextFamily;
      Exclude(FDefaultStyle,fsBold); Exclude(FDefaultStyle,fsItalic);
      if (FTextStyle.Series='b') or (FTextStyle.Series='bx') then Include(FDefaultStyle,fsBold);
      if (Pos('it',FTextStyle.Shape)>0) or (Pos('sl',FTextStyle.Shape)>0) then Include(FDefaultStyle,fsItalic);
      if FontCommand then MaybeCorrect(FTextStyle,FDefaultStyle,False);
      Size:=EnsureRange(Round(FTextStyle.Points*FMathBaseSize/DocumentFontSize),1,240);
    end;
    if Pos('\textcolor',N.Prefix)=1 then begin
      P:=1; ReadTeXCommand(N.Prefix,P); Key:=ReadTeXGroup(N.Prefix,P,'[',']');
      S:=ReadTeXGroup(N.Prefix,P,'{','}');
      FDefaultColor:=TextColorAt(N,S,Key);
    end;
    if (N.Kind=mkRaw) and ((N.Text='{') or (N.Text='}')) then GrayBrace(N.Text)
    else if (N.Kind=mkRaw) and (Trim(N.Text)<>'') then Prose(N,Size);
    if (N.Kind=mkGroup) and (N.Prefix='{') and (N.Text<>'@beamer:argument') then GrayBrace('{');
    for I:=0 to N.Children.Count-1 do Walk(TMathNode(N.Children[I]),Size);
    if FontCommand then MaybeCorrect(OldTextStyle,OldStyle,True);
    if (N.Kind=mkGroup) and (N.Prefix='{') and (N.Suffix='}') and (N.Text<>'@beamer:argument') then GrayBrace('}');
    FDefaultFont:=OldFont; FDefaultStyle:=OldStyle; FDefaultHeight:=OldHeight; FDefaultColor:=OldColor;
    finally
      HideEditingMarks:=OldMarks;
      if Scoped then begin
        Shape:=SavedShape; TextAlign:=SavedAlign; FLineWidth:=SavedLineWidth; LineSkipScope:=SkipScope.Parent;
        if Width<>SavedWidth then begin Width:=SavedWidth; FMathWidth:=Width-20; end;
      end;
      if N.Kind=mkEnvironment then Dec(EnvironmentDepth);
      { A row is a sequence of tokens, so its declarations remain in effect
        until the surrounding TeX group closes or the paragraph is appended. }
      if not Declaration and (N.Kind<>mkRow) then begin FTextStyleDepth:=OldTextDepth; FTextStyle:=OldTextStyle; end;
      if LocalScope<>nil then begin MacroScopes.Delete(MacroScopes.Count-1); Macros:=OuterScope; LocalScope.Free; end;
    end;
  end;
  procedure Walk(N:TMathNode; Size:Integer);
  var Name,Role,ThemeFont:string; Caption:TDraftBox; First,I,OldDepth:Integer; State:TBeamerNodeState; OldColor:TColor;
      SavedTextStyle:TTeXTextStyle;
  begin
    if TrackPageTimes then PageSourceCursor:=EnsureRange(MathSourceOffset(N)-SourceBase,0,Length(FSource));
    if (N.Kind=mkTextCommand) and (Copy(N.Text,1,6)='\color') then begin
      I:=1; Name:=ReadTeXCommand(N.Text,I);
      if Name='color' then begin
        Role:=ReadTeXGroup(N.Text,I,'[',']'); Name:=ReadTeXGroup(N.Text,I,'{','}');
        FDefaultColor:=TextColorAt(N,Name,Role); Exit;
      end;
    end;
    if N.Hidden and (N.Kind=mkRaw) then Exit;
    if PageLayout and (Macros<>nil) and Macros.Presentation and (FBeamerProjection=nil) and not N.SourceEditing and
      (N.Kind<>mkRow) and not ((MathPreviewNode(N).Kind=mkEnvironment) and (MathPreviewNode(N).Text='frame')) then Exit;
    Role:=BeamerNodeRole(N);
    if (Role='usebeamerfont') or (Role='usebeamercolor') then begin WalkContent(N,Size); Exit; end;
    if (Role='pause') or (Role='frametitle') or (Role='framesubtitle') or (Role='framezoom') then Exit;
    State:=Default(TBeamerNodeState); if FBeamerProjection<>nil then State:=FBeamerProjection.State(N);
    if State.Visibility=bvAbsent then Exit;
    if (Role='titlepage') or (Role='maketitle') then begin
      EndDisplay; NewLine; Caption:=BeamerTitlePage(Width-20-LeftIndent-RightIndent);
      Caption.X:=10+LeftIndent; Caption.Y:=Y; FRoot.Children.Add(Caption); Inc(Y,Caption.H);
      LineStart:=FRoot.Children.Count; X:=10+LeftIndent; PreviousBaseline:=-1; PreviousDepth:=0; Exit;
    end;
    First:=FRoot.Children.Count; OldColor:=FDefaultColor;
    if (Role='alert') and (FBeamerProjection=nil) then State.Alert:=True;
    ThemeFont:='';
    if State.Alert then begin FDefaultColor:=PresentationTheme.Color('alerted text'); ThemeFont:=PresentationTheme.Font('alerted text'); end
    else if Role='structure' then begin FDefaultColor:=PresentationTheme.Color('structure'); ThemeFont:=PresentationTheme.Font('structure'); end;
    SavedTextStyle:=FTextStyle; OldDepth:=FTextStyleDepth;
    if ThemeFont<>'' then begin ApplyTextStyle(FTextStyle,ThemeFont,Directory); Inc(FTextStyleDepth); end;
    if FTextStyleDepth>0 then Size:=EnsureRange(Round(FTextStyle.Points*FMathBaseSize/DocumentFontSize),1,1920);
    try WalkContent(N,Size); finally
      FDefaultColor:=OldColor;
      if ThemeFont<>'' then begin FTextStyle:=SavedTextStyle; FTextStyleDepth:=OldDepth; end;
    end;
    if State.Visibility=bvCovered then for I:=First to FRoot.Children.Count-1 do TDraftBox(FRoot.Children[I]).Covered:=True;
    if HideEditingMarks or HideEnvironmentCaptions or (N.Kind=mkFormula) or
      ((N.Kind=mkEnvironment) and (N.Text='minipage')) or
      ((N.Kind=mkEnvironment) and ((N.Text='wrapfigure') or (N.Text='wraptable'))) then Exit;
    Name:=MathEnvironmentName(N); if Name='' then Exit;
    EndDisplay; NewLine; Caption:=EditingCaption(Name);
    Caption.X:=10+LeftIndent; Caption.Y:=Y+2; FRoot.Children.Add(Caption);
    Inc(Y,Caption.H+4); LineStart:=FRoot.Children.Count; X:=10+LeftIndent;
    PreviousBaseline:=-1; PreviousDepth:=0; LastWasSpace:=True;
  end;
  procedure PageMarks(N:TMathNode);
  var I,J,K,Offset:Integer; P:Integer; Name:string; Box:TDraftBox; Info:TMacroInfo; Marked,OldMarks:Boolean;
  begin
    if N.Hidden or IsProseGroup(N) then Exit;
    Marked:=N.Kind in [mkDefinition,mkComment];
    if N.Kind in [mkCommand,mkUnknownCommand] then begin
      P:=1; Name:=ReadTeXCommand(N.TeX,P);
      Marked:=(Name='label') or IsTextStyleSwitch(Name);
      if (Macros<>nil) and not Marked then begin
        Info:=Macros.Find(Name); Marked:=(Info<>nil) and
          ((Info.PreviewAdapter='fontswitch') or (Info.PreviewAdapter='metadata') or (Info.PreviewAdapter='directive'));
      end;
    end;
    if Marked then begin
      OldMarks:=HideEditingMarks; HideEditingMarks:=False;
      try
        if Name='label' then Box:=LabelBox(N,Max(7,Round(FontSize*0.8))) else Box:=DefinitionBox(N,FontSize,Width-20);
      finally HideEditingMarks:=OldMarks; end;
      Offset:=N.SourceStart; K:=0;
      if Length(FPageLines)=0 then begin SetLength(FPageLines,1); FPageLines[0].SourceOffset:=Offset; end;
      for I:=1 to High(FPageLines) do if FPageLines[I].SourceOffset<=Offset then K:=I;
      Box.X:=10; Box.Y:=FPageLines[K].Bottom+FPageLines[K].EditorSpace+2;
      Inc(FPageLines[K].EditorSpace,Box.H+4); J:=FRoot.Children.Add(Box);
      SetLength(FPageOrigins,J+1); SetLength(FPageGroups,J+1); FPageOrigins[J]:=Box.Y; FPageGroups[J]:=K; Exit;
    end;
    for I:=0 to N.Children.Count-1 do PageMarks(TMathNode(N.Children[I]));
  end;
begin
  if (Context<>nil) and not Context.NativePageLayout and not FInheritedContext and
    HasPageReferences(Source) then EnsureNativePages(Canvas,Context,Directory,TeXEngine);
  PreviousRoot:=nil;
  if not CanReflow(Macros) or (FScale<>Scale) then Edit:=peRebuild;
  if Edit=peReparse then PreviousSource:=FSource;
  SourceIndex:=TMathSourceIndex.Create(Node);
  try
  if FBeamerThemeOwner and ((Macros=nil) or not Macros.Presentation) then begin
    FreeAndNil(FBeamerTheme); FBeamerThemeOwner:=False; FBeamerContext:='';
  end;
  { Each batch shares font choices only for the lifetime of one layout pass. }
  if PreparedShapes<>nil then FTextShapes:=PreparedShapes^;
  if DocumentFontSize=12 then FDefaultFont:=ResolveTeXFont('CMR12')
  else FDefaultFont:=ResolveTeXFont('CMR10');
  if FDefaultFont='' then FDefaultFont:='Latin Modern Roman';
  FDefaultStyle:=[]; FDefaultColor:=TextColorSeed; FDefaultHeight:=0; FMathLeaf:=False; FMathStyle:=''; FDisplayMath:=not Paragraph;
  FTextStyleDepth:=0;
  if DocumentFontSize<=0 then DocumentFontSize:=10;
  if DocumentFontSize=11 then SetMathSizes(FMathSize,10.95,Directory,Macros)
  else SetMathSizes(FMathSize,DocumentFontSize,Directory,Macros);
  FMathSize.SingleSizeDelimiter:=TeXEngine='lualatex';
  FMathSize.Level:=0; FMathBaseSize:=FontSize; FCramped:=False; FInHeading:=False;
  FillChar(FSymbolMetrics,SizeOf(FSymbolMetrics),0);
  if TextStyleSeed.Points>0 then begin FTextStyle:=TextStyleSeed; FTextStyleDepth:=1; end
  else if PreparedTextStyle<>nil then FTextStyle:=PreparedTextStyle^
  else if Context<>nil then FTextStyle:=Context.ParagraphTextStyle(HeadingContext,Directory,TeXEngine,Macros)
  else FTextStyle:=InitialTextStyle(HeadingContext,Directory,TeXEngine,Macros);
  FCanvas:=Canvas; FLayoutCanvas:=Canvas;
  { Native font changes can reset PixelsPerInch on Qt. Layout distances use
    the document's exact preview scale rather than a rounded native font size. }
  FEmFactor:=Canvas.Font.PixelsPerInch/72;
  if PixelsPerEm>0 then FEmFactor:=PixelsPerEm/Max(1,FontSize);
  FPointPixels:=MeasureEm(FontSize)/DocumentFontSize;
  FLayout:=Previous; FSource:=Source; FScale:=Scale; ColorScope:=-1;
  SpaceFactor:=1000; LastPrinted:=Length(FSource); WordSkipRevision:=High(QWord);
  while (LastPrinted>0) and (FSource[LastPrinted]<=' ') do Dec(LastPrinted);
  FPageContributions:=nil; PageSourceCursor:=0;
  FColumnMeasure:=Default(TColumnMeasure);
  FTextEdges:=Default(TPageTextEdges); FFirstTextBox:=-1; FLastTextBox:=-1; FLastTextBottom:=0;
  SuppressInterline:=False; EnvironmentDepth:=0;
  ListParagraph:=Default(TListParagraph);
  ListLevels[False]:=0; ListLevels[True]:=0;
  ParagraphOpen:=False; HadParagraph:=False;
  { A repeated assignment can become effective after an edit in an earlier
    block. Keep its paragraph positions even while the register value matches. }
  TrackPageTimes:=PageLayout and ((Pos('\topskip',Source)>0) or ((Context<>nil) and
    Context.PageTopSkipChanges(ContextOffset,ContextOffset+Length(Source))));
  if FStyles=nil then FStyles:=TTeXStyles.Create;
  if StyleSeed<>nil then FStyles.Assign(StyleSeed)
  else if PreparedStyles<>nil then FStyles.Assign(PreparedStyles)
  else begin
    if FBaseStyles=nil then FBaseStyles:=TTeXStyles.Create;
    if (FStyleContext<>HeadingContext) or (FStyleDirectory<>Directory) or (FStyleContext='') or
       ((Macros<>nil) and (FStyleRegistryRevision<>Macros.Revision)) then begin
      FBaseStyles.Load(HeadingContext,Directory,Macros); FStyleContext:=HeadingContext; FStyleDirectory:=Directory;
      if Macros<>nil then FStyleRegistryRevision:=Macros.Revision else FStyleRegistryRevision:=0;
    end;
    FStyles.Assign(FBaseStyles);
  end;
  if (Edit<>peWord) and (not MeasureOnly or PageLayout or (FLayout<>nil) or (Generated<>nil)) then begin
    if FNodes=nil then FNodes:=TList.Create;
    FNodes.Clear; MathFields(Node,FNodes);
    if FFieldIndex=nil then FFieldIndex:=TMathFieldIndex.Create;
    FFieldIndex.Build(FNodes);
  end;
  { New words inherit the paragraph's compiled body face and exact pixel size.
    Otherwise an unmapped inserted word falls back to a different optical size. }
  if FLayout<>nil then for FieldIndex:=0 to FNodes.Count-1 do
    if (TMathNode(FNodes[FieldIndex]).Kind=mkProse) and
       (TMathNode(FNodes[FieldIndex]).Parent=Node) then begin
      FontIndex:=AnchorFor(TMathNode(FNodes[FieldIndex]).ID);
      if (FontIndex>=0) and (FLayout.Anchors[FontIndex].SourceLength>0) then begin
        FDefaultFont:=FLayout.Anchors[FontIndex].FontName;
        FDefaultHeight:=Max(1,Round(FLayout.Anchors[FontIndex].FontHeight*FScale)); Break;
      end;
    end;
  RestoreEditingSpace;
  NextPart:=0; NextRun:=0;
  if Edit<>peWord then begin
    RunCount:=InlineRunCount;
    if not FReusableWords or (RunCount<>Length(FInlineRuns)) then Edit:=peRebuild;
  end;
  if Edit<>peRebuild then begin PreviousRoot:=FRoot; FRoot:=nil; end
  else begin
    FreeAndNil(FRoot); FInlineRuns:=nil; SetLength(FInlineRuns,RunCount);
    FRegions:=nil; FRegionHint:=0;
  end;
  FRoot:=TDraftBox.Create; FTitle:=nil;
  FSourceMapPending:=False;
  TextAlign:=DefaultParagraphAlignment((Macros<>nil) and Macros.Presentation);
  LineSkipScope:=nil; ResetShape;
  if not (HboxLayout or FVerticalBox) then FLineWidth:=0;
  if FInheritedContext then Width:=Max(21,Width) else Width:=Max(80,Width);
  AlignDepth:=0; LeftIndent:=0; RightIndent:=0; HeadingHang:=0; HeadingUppercase:=False; X:=10; Y:=10; LineStart:=0; Above:=0; Below:=0; LineBaseline:=-1; AnchorShift:=0; AnchorLine:=-1;
  { Only unchanged compiled text can supply line anchors. Native cells
    share the full source, so avoid scanning it once per cell. }
  Reflow:=(FLayout=nil) or (FSource<>FLayout.Source) or HasCodeObjects(Node) or ContainsCJK(FSource);
  LastWasSpace:=not HboxLayout;
  VerticalGlue:=0; AfterDisplay:=False; PreviousBaseline:=-1; PreviousDepth:=0; DisplayBottom:=0; DisplayBelow:=0; CaptionFlow:=False; LabelFlow:=False; DescriptionFlow:=False; ListDepth:=0; ExplicitHorizontal:=False;
  Footnotes:=nil; FootnoteNumber:=0;
  FEquationCounter:=0; FMathWidth:=Width-20;
  WrapBottom:=0; WrapLeft:=0; WrapRight:=0;
  AutoIndent:=Paragraph and not TableCellLayout and not SuppressParagraphIndent and (Node.Parent=nil);
  UseClassIndent:=AutoIndent and (PageLayout or FVerticalBox or
    ((Pos('ctex',HeadingContext)>0) and DocumentUsesCTeX(HeadingContext)));
  RunInPending:=False; ParagraphIndent:=0;
  Sections:=InitialSectionState(FStyles.HasChapters,FStyles.NumberDepth);
  if Context<>nil then begin
    Sections:=Context.SectionStateBefore(ContextOffset);
    FEquationCounter:=Context.CounterBefore('equation',ContextOffset);
    if Paragraph and (Node.Parent=nil) and (StyleSeed=nil) and not (TableCellLayout or HboxLayout) then begin
      TextAlign:=Context.ParagraphAlignmentAt(ContextOffset);
      FTextStyle.Lengths:=TextAlign.Lengths;
    end;
  end else if not TableCellLayout then begin
    if FCounterContext=nil then FCounterContext:=TTeXContext.Create;
    FCounterContext.Load(HeadingContext,Directory,TeXEngine);
    Sections:=FCounterContext.SectionStateBefore(Length(HeadingContext)+1);
    FEquationCounter:=FCounterContext.CounterBefore('equation',Length(HeadingContext)+1);
    if Paragraph and (Node.Parent=nil) and (StyleSeed=nil) and not HboxLayout then begin
      TextAlign:=FCounterContext.ParagraphAlignmentAt(Length(HeadingContext));
      FTextStyle.Lengths:=TextAlign.Lengths;
    end;
  end;
  SuppressNextIndent:=TextAlign.SuppressIndent;
  IndentPending:=AutoIndent and not SuppressNextIndent;
  ParagraphLineStyle:=FTextStyle;
  if (TextAlign.Mode<>paJustified) or not CompareMem(@TextAlign.Skips,@JustifiedParagraphSkips,SizeOf(TextAlign.Skips)) then Reflow:=True;
  if Context<>nil then FootnoteNumber:=Context.CounterBefore('footnote',ContextOffset)
  else if FCounterContext<>nil then FootnoteNumber:=FCounterContext.CounterBefore('footnote',Length(HeadingContext)+1);
  SavedMacros:=Macros; WorkingMacros:=nil;
  MacroScopes:=TList.Create; FMacroScopes:=MacroScopes;
  SeedSectionState:=False;
  if (Context<>nil) and (Macros<>nil) and not FInheritedContext and (Node.Parent=nil) then begin
    RegistrySections:=Macros.Sections;
    SeedSectionState:=RegistrySections.Enabled and not CompareMem(@RegistrySections,@Sections,SizeOf(Sections));
  end;
  if SeedSectionState or HasMacroDefinitions(Node) then begin
    if Macros<>nil then WorkingMacros:=Macros.Clone else begin WorkingMacros:=TMacroRegistry.Create; WorkingMacros.Load('',Directory); end;
    Macros:=WorkingMacros;
    if SeedSectionState then Macros.Sections:=Sections;
  end;
  MacroScopes.Add(Macros);
  try
    if Paragraph and (Generated<>nil) and IsGeneratedTeXBlock(FSource) then begin
      NativeNode:=Node;
      for FieldIndex:=0 to FNodes.Count-1 do begin
        NativeP:=1; NativeCommand:=ReadTeXCommand(TMathNode(FNodes[FieldIndex]).Text,NativeP);
        if (TMathNode(FNodes[FieldIndex]).Kind=mkCommand) and IsGeneratedTeXCommand(NativeCommand) then begin
          NativeNode:=TMathNode(FNodes[FieldIndex]); Break;
        end;
      end;
      Standalone:=GeneratedBox(NativeNode,Width); Standalone.X:=Max(0,(Width-Standalone.W) div 2); Standalone.Y:=0;
      FRoot.Children.Add(Standalone); Y:=Standalone.H; LineStart:=FRoot.Children.Count;
    end else if Paragraph then Walk(Node,FontSize)
    else begin Standalone:=MathBox(Node,FontSize); X:=Max(10,(Width-Standalone.W) div 2); Append(Standalone); end;
  finally FMacroScopes:=nil; MacroScopes.Free; Macros:=SavedMacros; WorkingMacros.Free; end;
  PageSourceCursor:=Length(Source); NewLine; if AfterDisplay then Y:=DisplayBottom+DisplayBelow;
  FTextEdges.EndsText:=(FLastTextBox>=0) and ((PreviousBaseline>=0) or SuppressInterline) and (WrapBottom<=Y);
  FTextEdges.SuppressAfter:=SuppressInterline;
  FTextEdges.EndSkip:=EnsureRange(VerticalGlue,0,High(Word));
  FTextEdges.StartShrink:=Min(FTextEdges.StartShrink,FTextEdges.StartSkip);
  FieldIndex:=0; for NoteIndex:=0 to High(Footnotes) do if not Footnotes[NoteIndex].Marginal then Inc(FieldIndex);
  if FieldIndex>0 then begin
    Inc(Y,Round(MeasureEm(FontSize)*0.6)); NoteBox:=TDraftBox.Create; NoteBox.Shape:=22; NoteBox.W:=Max(30,Round((Width-20)*0.4)); NoteBox.H:=1; NoteBox.X:=10; NoteBox.Y:=Y;
    FRoot.Children.Add(NoteBox); Inc(Y,Round(MeasureEm(FontSize)*0.5));
    for NoteIndex:=0 to High(Footnotes) do begin
      if Footnotes[NoteIndex].Marginal then Continue;
      NoteBox:=Footnotes[NoteIndex].Box; NoteBox.X:=30; NoteBox.Y:=Y; FRoot.Children.Add(NoteBox); Footnotes[NoteIndex].Box:=nil;
      NoteMark:=NoteMarker(Footnotes[NoteIndex].Number,-1,DocumentFontSize-2,Footnotes[NoteIndex].LocalNote);
      NoteMark.X:=30-NoteMark.W; NoteMark.Y:=Y+NoteBox.Baseline-NoteMark.Baseline; FRoot.Children.Add(NoteMark);
      Inc(Y,NoteBox.H+2);
    end;
  end;
  Height:=Max(Y,WrapBottom)+10;
  if Paragraph and (Generated<>nil) and IsGeneratedTeXBlock(FSource) then Height:=Y;
  if not Reflow then Height:=Max(Height,Round(FLayout.Height*FScale));
  MarginBottom:=-MaxInt;
  FFirstMargin:=FRoot.Children.Count;
  for NoteIndex:=0 to High(Footnotes) do if Footnotes[NoteIndex].Marginal then begin
    NoteBox:=Footnotes[NoteIndex].Box; NoteMark:=Footnotes[NoteIndex].Anchor;
    NoteBox.Y:=Max(NoteMark.Y+NoteMark.Baseline-NoteBox.Baseline,MarginBottom);
    MarginBottom:=NoteBox.Y+NoteBox.H+Round(MarginPush*MarginEm);
    FRoot.Children.Add(NoteBox); Footnotes[NoteIndex].Box:=nil;
  end;
  FBaseHeight:=Height; FPageLines:=nil; FPageOrigins:=nil; FPageGroups:=nil; FAppliedPageShifts:=nil;
  FPageSpaces:=nil; FTrailingPageSpace:=Default(TPageSpace);
  if PageLayout and not ((Generated<>nil) and Generated.IsNative and IsGeneratedTeXBlock(FSource)) then begin
    FRoot.OffsetChildren(0,-10);
    Height:=Max(0,Height-20); FBaseHeight:=Height;
    PageLines;
    if FTrailingPageSpace.Natural<>0 then FBaseHeight:=Max(0,Max(Y-FTrailingPageSpace.Natural,WrapBottom)-10);
    if not MeasureOnly then PageMarks(Node);
  end;
  UpdateSourceMap;
  if PreparedShapes<>nil then PreparedShapes^:=FTextShapes;
  finally
    FTextShapes:=nil; FEmptyMetrics:=nil;
    FreeAndNil(FExpansionTemplate); FExpansionSource:='';
    for NoteIndex:=0 to High(Footnotes) do Footnotes[NoteIndex].Box.Free;
    PreviousRoot.Free;
    SourceIndex.Free;
  end;
end;
procedure TParagraphDraft.UpdateSourceMap;
begin
  FLinks:=nil; FSourceToggles:=nil;
  FSourceMapPending:=not MeasureOnly and (FRoot<>nil);
  if DeferSourceMap or not FSourceMapPending then FRegions:=nil
  else BuildSourceMap;
end;
procedure TParagraphDraft.BuildSourceMap;
var RegionCount,LinkCount,ToggleCount:Integer; SavedCanvas:TCanvas;
begin
  if not FSourceMapPending or (FRoot=nil) then Exit;
  SavedCanvas:=FCanvas; FCanvas:=FLayoutCanvas;
  RegionCount:=0; LinkCount:=0; ToggleCount:=0;
  try
    { Reuse storage on an edit. SetLength also detaches any shared snapshot. }
    SetLength(FRegions,FRegionHint);
    Collect(FRoot,0,0,0,RegionCount,LinkCount,ToggleCount);
    FRegionHint:=RegionCount;
    MergeWordRegions(RegionCount);
    SetLength(FLinks,LinkCount); SetLength(FSourceToggles,ToggleCount);
    FSourceMapPending:=False;
  finally FCanvas:=SavedCanvas; end;
end;
function TParagraphDraft.GetRegions:TDraftRegions;
begin BuildSourceMap; Result:=FRegions; end;
function TParagraphDraft.GetLinks:TDraftLinks;
begin BuildSourceMap; Result:=FLinks; end;
function TParagraphDraft.GetSourceToggles:TDraftSourceToggles;
begin BuildSourceMap; Result:=FSourceToggles; end;
procedure TParagraphDraft.CodeStops(Box:TDraftBox; var Stops:TCharStops);
var I,Count:Integer;
begin
  SetLength(Stops,Box.CharCount+1); Stops[0]:=0;
  if Box.TextMonospaced then begin
    Count:=Length(Box.Text);
    for I:=1 to Count-1 do Stops[I]:=Round(I*Double(Box.W)/Count);
    for I:=Max(1,Count) to Box.CharCount do Stops[I]:=Box.W;
    Exit;
  end;
  SelectBoxFont(Box);
  SourceTextStops(FCanvas,Box.Text,Box.W,Stops);
end;
procedure TParagraphDraft.Collect(Box:TDraftBox; X,Y,Slide:Integer; var RegionCount,LinkCount,ToggleCount:Integer);
var I,N,J,K,Total,GlyphIndex,FirstRegion,FirstLink,FirstToggle:Integer; MeasureText:string; Em:Double; G:TTeXTextGlyph; Ink,Clip,VisibleBounds:TRect; Field:TMathNode;
  procedure ProjectChildren;
  var M:TBoxTransform; J,K,AX,AY:Integer; Old:TRect;
  begin
    M:=TGraphicBox(Box).Transform;
    for J:=FirstRegion+Ord(Box.ID>=0) to RegionCount-1 do with FRegions[J] do begin
      Old:=Bounds; Bounds:=M.Project(Old,X,Y);
      Baseline:=EnsureRange(Round(M.YY*Baseline),0,Bounds.Height);
      if (AxisWidth>0) or (Abs(M.YX)>1E-6) or (M.XX<0) then begin
        if AxisWidth=0 then begin
          AxisWidth:=EnsureRange(Old.Width,1,High(Word)); AX:=AxisWidth; AY:=0;
        end else begin AX:=AxisX; AY:=AxisY; end;
        AxisX:=EnsureRange(Round(M.XX*AX+M.XY*AY),Low(SmallInt),High(SmallInt));
        AxisY:=EnsureRange(Round(M.YX*AX+M.YY*AY),Low(SmallInt),High(SmallInt));
        Continue;
      end;
      Stops:=Copy(Stops);
      for K:=0 to High(Stops) do
        Stops[K]:=Round(X+M.DX+M.XX*(Old.Left-X+Stops[K])+M.XY*((Old.Top+Old.Bottom)/2-Y))-Bounds.Left;
    end;
    for J:=FirstLink to LinkCount-1 do FLinks[J].Bounds:=M.Project(FLinks[J].Bounds,X,Y);
    for J:=FirstToggle to ToggleCount-1 do with FSourceToggles[J] do begin
      Bounds:=M.Project(Bounds,X,Y); PreviewBounds:=M.Project(PreviewBounds,X,Y);
    end;
  end;
  procedure IncludeInk(Index,OriginX:Integer; OffsetY:Integer=0; WidthScale:Double=1);
  begin
    Ink:=TeXGlyphInkBounds(Index,OriginX,Y+Box.Baseline-OffsetY,Em,WidthScale);
    FRegions[N].Bounds.Left:=Min(FRegions[N].Bounds.Left,Ink.Left);
    FRegions[N].Bounds.Right:=Max(FRegions[N].Bounds.Right,Ink.Right);
    FRegions[N].Bounds.Top:=Min(FRegions[N].Bounds.Top,Ink.Top);
    FRegions[N].Bounds.Bottom:=Max(FRegions[N].Bounds.Bottom,Ink.Bottom);
  end;
begin
  if Box.Covered then Exit;
  if Box.Slide>0 then Slide:=Box.Slide;
  FirstRegion:=RegionCount; FirstLink:=LinkCount; FirstToggle:=ToggleCount;
  Inc(X,Box.X); Inc(Y,Box.Y);
  if Box.ToggleOffset>=0 then begin
    N:=ToggleCount; Inc(ToggleCount);
    if N=Length(FSourceToggles) then SetLength(FSourceToggles,Max(4,N*2));
    FSourceToggles[N].Bounds:=Rect(X+(Box.W-28) div 2,Y,X+(Box.W+28) div 2,Y+28);
    FSourceToggles[N].PreviewBounds:=Box.Art.Anchor; Types.OffsetRect(FSourceToggles[N].PreviewBounds,X,Y);
    FSourceToggles[N].Offset:=Box.ToggleOffset; FSourceToggles[N].Formula:=Box.ToggleFormula;
    FSourceToggles[N].Expanded:=Box.Art.AccentVariant<>0;
  end;
  if Box.LinkOffset>=0 then begin
    N:=LinkCount; Inc(LinkCount);
    if N=Length(FLinks) then SetLength(FLinks,Max(4,N*2));
    FLinks[N].Bounds:=Rect(X,Y,X+Box.W,Y+Box.H);
    FLinks[N].Offset:=Box.LinkOffset; FLinks[N].ID:=Box.ID;
  end;
  if ((Box.ID>=0) and not Box.VerticalAdjustment) or (Box.DefinitionArgument>=0) then
  begin
    N:=RegionCount; Inc(RegionCount);
    if N=Length(FRegions) then SetLength(FRegions,Max(16,N*2));
    FRegions[N].ID:=Box.ID; FRegions[N].Slide:=EnsureRange(Slide,0,High(Word)); FRegions[N].Column:=0;
    FRegions[N].Bounds:=Rect(X,Y,X+Max(3,Box.W),Y+Box.H);
    FRegions[N].SourceMapped:=Box.SourceMapped; FRegions[N].AxisWidth:=0;
    FRegions[N].DefinitionArgument:=Box.DefinitionArgument; FRegions[N].DefinitionOffset:=Box.DefinitionOffset;
    FRegions[N].Baseline:=Box.Baseline;
    Field:=FieldByID(Box.ID);
    { A code column has the same caret height for ink and whitespace. }
    if (Box.TextRun.Valid or (Box.Shape=11)) and not Box.Cached and (Box.Text<>'') and
      (Trim(Box.Text)<>'') and not ((Field<>nil) and (Field.Parent<>nil) and (Field.Parent.Kind=mkVerbatim)) then begin
      FRegions[N].Bounds.Top:=Y+Box.Baseline-Box.InkAbove;
      FRegions[N].Bounds.Bottom:=Y+Box.Baseline+Max(1,Box.InkBelow);
      Em:=MeasureEm(Box.Size); if Box.TextEm>0 then Em:=Box.TextEm;
      if Box.Shape=11 then IncludeInk(Box.Glyph,X)
      else if OutlinesReady(Box) then for J:=0 to High(Box.TextRun.Glyphs) do begin
        G:=Box.TextRun.Glyphs[J]; GlyphIndex:=G.Outline-1;
        if GlyphIndex>=0 then IncludeInk(GlyphIndex,X+Round(G.X*Em),Round(G.Y*Em),GlyphWidthScale(Box,G,GlyphIndex));
      end;
      FRegions[N].Baseline:=Box.Baseline-(FRegions[N].Bounds.Top-Y);
    end;
    if Box.Shape=7 then begin
      Em:=MeasureEm(Box.Size);
      FRegions[N].Bounds:=Rect(X+Min(0,Box.W),Min(Y,Y+Box.Baseline-Round(Em*0.75)),
        X+Max(6,Box.W),Max(Y+Box.H,Y+Box.Baseline+4));
      FRegions[N].Baseline:=Y+Box.Baseline-FRegions[N].Bounds.Top;
    end;
    if Box.SourceMapped then begin
      Em:=MeasureEm(Box.Size);
      FRegions[N].Bounds.Top:=Min(FRegions[N].Bounds.Top,Y+Box.Baseline-Round(Em*0.75));
      FRegions[N].Bounds.Bottom:=Max(FRegions[N].Bounds.Bottom,Y+Box.Baseline+Round(Em*0.2));
      FRegions[N].Baseline:=Y+Box.Baseline-FRegions[N].Bounds.Top;
    end;
    FRegions[N].FirstChar:=Box.FirstChar; FRegions[N].CharCount:=Box.CharCount;
    if Box.CharCount<0 then FRegions[N].CharCount:=UTF8Length(Box.Text);
    if Box.CodeText and (Length(Box.Stops)=0) then CodeStops(Box,Box.Stops);
    if Length(Box.Stops)>0 then begin
      { Unshifted regions can share the box's measured caret stops. }
      if FRegions[N].Bounds.Left<X then FRegions[N].Stops:=Copy(Box.Stops)
      else FRegions[N].Stops:=Box.Stops;
    end
    else if (FRegions[N].CharCount=0) and (FRegions[N].Bounds.Left=X) then
      FRegions[N].Stops:=nil
    else if (FRegions[N].CharCount<=1) or (Box.Shape=11) or (Box.Text='') then
    begin
      { Glyphs and generated objects use their measured bounds. Measuring an
        empty Text for a nonempty source command would collapse every stop. }
      SetLength(FRegions[N].Stops,FRegions[N].CharCount+1);
      for J:=0 to FRegions[N].CharCount do
        FRegions[N].Stops[J]:=Round(Double(Box.W)*J/Max(1,FRegions[N].CharCount));
    end
    else
    begin
      SelectBoxFont(Box);
      MeasureText:=Box.Text; if Box.GlyphText<>'' then MeasureText:=Box.GlyphText;
      Total:=Max(1,TeXTextWidth(FCanvas,MeasureText));
      SetLength(FRegions[N].Stops,FRegions[N].CharCount+1); FRegions[N].Stops[0]:=0;
      SourceTextStops(FCanvas,MeasureText,Total,FRegions[N].Stops);
      if Box.W<>Total then for J:=1 to FRegions[N].CharCount do
        FRegions[N].Stops[J]:=Round(Double(Box.W)*FRegions[N].Stops[J]/Total);
    end;
    if FRegions[N].Bounds.Left<X then
      for J:=0 to High(FRegions[N].Stops) do Inc(FRegions[N].Stops[J],X-FRegions[N].Bounds.Left);
    { A default is displayed without adding [value] to the document. Its
      source field remains empty until the user explicitly starts editing. }
    if (Field<>nil) and (MissingOptionalArgument(Field)<>nil) then begin
      FRegions[N].FirstChar:=0; FRegions[N].CharCount:=0; SetLength(FRegions[N].Stops,1);
      FRegions[N].Stops[0]:=0;
    end;
  end;
  for I:=0 to Box.Children.Count-1 do Collect(TDraftBox(Box.Children[I]),X,Y,Slide,RegionCount,LinkCount,ToggleCount);
  if Box is TColumnBox then
    for J:=FirstRegion to RegionCount-1 do FRegions[J].Column:=TColumnBox(Box).Number;
  if Box.Shape=GraphicBoxShape then ProjectChildren;
  if Box.ClipChildren then begin
    Clip:=Rect(X,Y,X+Box.W,Y+Box.H); K:=FirstRegion;
    for J:=FirstRegion to RegionCount-1 do if IntersectRect(VisibleBounds,FRegions[J].Bounds,Clip) then begin
      if K<>J then FRegions[K]:=FRegions[J];
      Dec(FRegions[K].Baseline,VisibleBounds.Top-FRegions[K].Bounds.Top);
      if (VisibleBounds.Left<>FRegions[K].Bounds.Left) or (VisibleBounds.Right<>FRegions[K].Bounds.Right) then begin
        FRegions[K].Stops:=Copy(FRegions[K].Stops);
        for I:=0 to High(FRegions[K].Stops) do
          FRegions[K].Stops[I]:=EnsureRange(FRegions[K].Stops[I]+FRegions[K].Bounds.Left-VisibleBounds.Left,0,VisibleBounds.Width);
      end;
      FRegions[K].Bounds:=VisibleBounds; Inc(K);
    end;
    for J:=K to RegionCount-1 do FRegions[J].Stops:=nil;
    RegionCount:=K; K:=FirstLink;
    for J:=FirstLink to LinkCount-1 do if IntersectRect(VisibleBounds,FLinks[J].Bounds,Clip) then begin
      FLinks[K]:=FLinks[J]; FLinks[K].Bounds:=VisibleBounds; Inc(K);
    end;
    LinkCount:=K; K:=FirstToggle;
    for J:=FirstToggle to ToggleCount-1 do if IntersectRect(VisibleBounds,FSourceToggles[J].Bounds,Clip) then begin
      FSourceToggles[K]:=FSourceToggles[J]; Inc(K);
    end;
    ToggleCount:=K;
  end;
end;
procedure TParagraphDraft.MergeWordRegions(RegionCount:Integer);
var I,J,K,Count,OldCount,TailID,TailChar:Integer; Last:TMathNode;
begin
  TailID:=-1; TailChar:=0;
  if FNodes.Count>0 then begin
    Last:=TMathNode(FNodes.Last);
    if (Last.Kind=mkProse) and not IsCodeField(Last) and
      (MathSourceOffset(Last)-SourceBase+Length(Last.Text)=Length(FSource)) then begin
      TailID:=Last.ID; TailChar:=UTF8Length(TrimRight(Last.Text));
    end;
  end;
  { Combine consecutive words on one baseline. Size the shared stop array
    once even when the line contains thousands of tiny boxes. }
  Count:=0; I:=0;
  while I<RegionCount do begin
    if Count<>I then FRegions[Count]:=FRegions[I];
    Inc(I); J:=I;
    with FRegions[Count] do begin
      OldCount:=CharCount;
      if (AxisWidth=0) and not SourceMapped and (DefinitionArgument<0) then
        while (J<RegionCount) and (FRegions[J].ID=ID) and (FRegions[J].Slide=Slide) and
          (FRegions[J].AxisWidth=0) and not FRegions[J].SourceMapped and (FRegions[J].DefinitionArgument<0) and
          (FirstChar+CharCount=FRegions[J].FirstChar) and
          not ((ID=TailID) and (FRegions[J].FirstChar>=TailChar)) and
          (Abs(Bounds.Top-FRegions[J].Bounds.Top)<=2) and (FRegions[J].Bounds.Left>=Bounds.Left) do begin
          Inc(CharCount,FRegions[J].CharCount);
          Bounds.Right:=Max(Bounds.Right,FRegions[J].Bounds.Right);
          Bounds.Bottom:=Max(Bounds.Bottom,FRegions[J].Bounds.Bottom);
          Inc(J);
        end;
      if J>I then SetLength(Stops,CharCount+1);
      while I<J do begin
        for K:=1 to Min(FRegions[I].CharCount,High(FRegions[I].Stops)) do
          Stops[OldCount+K]:=FRegions[I].Bounds.Left-Bounds.Left+FRegions[I].Stops[K];
        Inc(OldCount,FRegions[I].CharCount); Inc(I);
      end;
    end;
    Inc(Count);
  end;
  SetLength(FRegions,Count);
end;
function TParagraphDraft.PaintColor(Value:TColor):TColor;
begin if PreserveColors then Result:=Value else Result:=ThemeText(Value); end;
procedure TParagraphDraft.DrawBox(Box:TDraftBox; X,Y:Integer);
var I,J,N,Stroke,GlyphIndex,T:Integer; Em,WidthScale:Double; G:TTeXTextGlyph; Ink:TRect; Metrics:TLCLTextMetric;
    SavedColors:Boolean; Points:array of TPoint; Header:TDraftBox; Hover:TPoint;
  procedure Content(Canvas:TCanvas; Left,Top:Integer);
  var Previous:TCanvas; Clip:TRect;
  begin
    Previous:=FCanvas; Clip:=FPaintClip; FCanvas:=Canvas;
    if Canvas=Previous then FPaintClip:=Rect(0,0,0,0) else FPaintClip:=Canvas.ClipRect;
    try DrawBox(TDraftBox(Box.Children[0]),Left,Top);
    finally FCanvas:=Previous; FPaintClip:=Clip; end;
  end;
  function DisclosureVisible(Part:TDraftBox; Left,Top:Integer):Boolean;
  var Preview,Button:TRect;
  begin
    Preview:=Part.Art.Anchor; Types.OffsetRect(Preview,Left,Top);
    Button:=Rect(Left+(Part.W-28) div 2,Top,Left+(Part.W+28) div 2,Top+28);
    Result:=(Part.Art.AccentVariant<>0) or (PinnedSourceOffset=Part.ToggleOffset+1) or
      ((PinnedSourceOffset=0) and (PtInRect(Preview,Hover) or PtInRect(Button,Hover)));
  end;
  procedure DrawText(const Text:string; Left:Integer);
  var Top:Integer;
  begin
    if Text='' then Exit;
    Top:=Y;
    if FCanvas.GetTextMetrics(Metrics) then Top:=Y+Box.Baseline-Metrics.Ascender;
    {$IFDEF LCLwin32}
    if ((Length(Box.MathGlyphs)>0) or Box.TextRun.Valid) and
      DrawWidgetRun(FCanvas,Left,Top,Box.MathGlyphs,Text,Box.Stops) then Exit;
    {$ENDIF}
    FCanvas.TextOut(Left,Top,Text);
  end;
  procedure Delimiter(const Token:string; LeftSide:Boolean);
  var L,T,H,Mid,Sign,Span,Edge,Bend,GlyphIndex:Integer; V:string; SymbolEm:Double;
  begin
    V:=Token; if (V='') or (V='.') then Exit;
    if Box.Shape=5 then begin
      if LeftSide then GlyphIndex:=Box.LeftGlyph else GlyphIndex:=Box.RightGlyph;
      if GlyphIndex>=0 then begin
        SymbolEm:=Box.TextEm; if SymbolEm<=0 then SymbolEm:=MeasureEm(Box.Size);
        Ink:=TeXGlyphInkBounds(GlyphIndex,0,0,SymbolEm);
        H:=Max(1,Ink.Height); Mid:=Max(1,Ink.Width);
        T:=Y+Box.Baseline-Round(SymbolEm*0.25)-H div 2;
        if LeftSide then L:=X+(Box.Art.LeftWidth-Mid) div 2
        else L:=X+Box.W-Box.Art.RightWidth+(Box.Art.RightWidth-Mid) div 2;
        if DrawTeXGlyph(FCanvas,GlyphIndex,Rect(L,T,L+Mid,T+H),PaintColor(Box.Color),SymbolEm) then Exit;
      end;
    end;
    L:=X+2; Sign:=1; Span:=Box.Art.LeftWidth;
    if not LeftSide then begin L:=X+Box.W-2; Sign:=-1; Span:=Box.Art.RightWidth; end;
    if Box.Shape=4 then Span:=9;
    Span:=Max(1,Span-4); Edge:=L+Span*Sign; Bend:=L+Max(1,Span div 3)*Sign;
    T:=Y+1; H:=Max(8,Box.H-2);
    if Box.Children.Count>0 then begin
      T:=Y+Max(0,TDraftBox(Box.Children[0]).Y+InkTop(TDraftBox(Box.Children[0]))-2);
      H:=Max(10,Y+TDraftBox(Box.Children[0]).Y+TDraftBox(Box.Children[0]).H-T);
    end; Mid:=T+H div 2;
    if (V='\{') or (V='\}') or (V='\lbrace') or (V='\rbrace') then
    begin
      FCanvas.PolyBezier([Point(Edge,T),Point(Bend,T),Point(Bend,T+2),Point(Bend,T+H div 4),
        Point(Bend,Mid-2),Point(Bend,Mid-1),Point(L,Mid),
        Point(Bend,Mid+1),Point(Bend,Mid+2),Point(Bend,T+3*H div 4),
        Point(Bend,T+H-2),Point(Bend,T+H),Point(Edge,T+H)]);
    end
    else if (V='[') or (V=']') or (V='\lbrack') or (V='\rbrack') or
      (V='\llbracket') or (V='\rrbracket') or (Pos('floor',V)>0) or (Pos('ceil',V)>0) then begin
      if Pos('floor',V)=0 then FCanvas.Line(Edge,T,L,T);
      FCanvas.Line(L,T,L,T+H);
      if Pos('ceil',V)=0 then FCanvas.Line(L,T+H,Edge,T+H);
      if (Copy(V,1,3)='\ll') or (Copy(V,1,3)='\rr') then begin
        Inc(L,Sign*Max(2,Span div 2)); FCanvas.Line(L,T,L,T+H);
      end;
    end
    else if (V='|') or (V='\vert') or (V='\lvert') or (V='\rvert') or (V='\lVert') or (V='\rVert') or (V='\Vert') or (V='\|') then
    begin
      FCanvas.Pen.Width:=1;
      FCanvas.MoveTo(L, T); FCanvas.LineTo(L,T+H);
      if (V='\Vert') or (V='\lVert') or (V='\rVert') or (V='\|') then begin
        Inc(L,Min(3,Span)*Sign); FCanvas.Line(L,T,L,T+H);
      end;
    end
    else if (V='\langle') or (V='\rangle') or (V='<') or (V='>') then
      FCanvas.Polyline([Point(Edge,T),Point(L,Mid),Point(Edge,T+H)])
    else
      FCanvas.PolyBezier([Point(Edge,T),Point(Bend,T+H div 9),Point(L,T+H div 4),Point(L,Mid),
        Point(L,T+3*H div 4),Point(Bend,T+8*H div 9),Point(Edge,T+H)]);
  end;
begin
  if Box.Covered then Exit;
  if Box.InterCharacterGlue and (Box.Shape<>7) and (Box.Text='') and (Box.Children.Count=0) then Exit;
  Inc(X,Box.X); Inc(Y,Box.Y);
  Hover:=Point(SourceHover.X+FPaintOrigin.X,SourceHover.Y+FPaintOrigin.Y);
  if (Box.W>0) and (Box.H>0) and (FPaintClip.Right>FPaintClip.Left) and (FPaintClip.Bottom>FPaintClip.Top) then begin
    I:=Max(4,Round(MeasureEm(Box.Size)));
    if Box is TLongTableRow then with TLongTableRow(Box) do begin
      if (HeadCopy<>nil) and not HeadCopy.Covered then Inc(I,HeadCopy.H);
      if (FootCopy<>nil) and not FootCopy.Covered then Inc(I,FootCopy.H);
    end;
    if (X+Box.W+I<FPaintClip.Left) or (X-I>FPaintClip.Right) or
       (Y+Box.H+I<FPaintClip.Top) or (Y-I>FPaintClip.Bottom) then Exit;
  end;
  if (Box.Shape=GraphicBoxShape) and (Box.Children.Count>0) then begin
    Header:=TDraftBox(Box.Children[0]);
    TGraphicBox(Box).Transform.Paint(FCanvas,Rect(X,Y,X+Box.W,Y+Box.H),Header.W,Header.H,@Content);
    Exit;
  end;
  SavedColors:=PreserveColors;
  if (Box.Shape=21) or ((Box.Shape=9) and (Box.FillColor<>clNone)) then PreserveColors:=True;
  try
  { Drawing images and filled accents can change native canvas brush state.
    Every box starts with transparent text and an ordinary ink pen. }
  FCanvas.Brush.Style:=bsClear;
  FCanvas.Pen.Color:=PaintColor(Box.Color); FCanvas.Pen.Width:=1; FCanvas.Pen.Style:=psSolid;
  if Box.Shape=CircledNumberShape then begin
    SelectBoxFont(Box); FCanvas.Font.Color:=FCanvas.Pen.Color;
    if Box.FillColor<>clNone then begin
      FCanvas.Brush.Style:=bsSolid; FCanvas.Brush.Color:=FCanvas.Pen.Color;
      I:=ColorToRGB(FCanvas.Pen.Color);
      if 3*(I and 255)+6*((I shr 8) and 255)+((I shr 16) and 255)<1280 then
        FCanvas.Font.Color:=clWhite else FCanvas.Font.Color:=clBlack;
    end;
    I:=X+(Box.W-Box.H) div 2;
    FCanvas.Pen.Width:=Max(1,Round(Box.H*0.06));
    FCanvas.Ellipse(I,Y,I+Box.H,Y+Box.H);
    FCanvas.Brush.Style:=bsClear; FCanvas.Pen.Width:=1;
    T:=Y+(Box.H-FCanvas.TextHeight(Box.GlyphText)) div 2;
    FCanvas.TextOut(X+(Box.W-TeXTextWidth(FCanvas,Box.GlyphText)) div 2,T,Box.GlyphText);
    Exit;
  end;
  if (Box.Shape=25) and (Box.FillColor<>clNone) then begin
    FCanvas.Brush.Style:=bsSolid; FCanvas.Brush.Color:=PaintColor(Box.FillColor);
    FCanvas.FillRect(Rect(X,Y,X+Box.W,Y+Box.H)); FCanvas.Brush.Style:=bsClear;
  end;
  if Box.Shape=22 then begin
    FCanvas.Brush.Style:=bsSolid; FCanvas.Brush.Color:=PaintColor(Box.Color);
    FCanvas.FillRect(Rect(X,Y,X+Box.W,Y+Box.H)); FCanvas.Brush.Style:=bsClear;
  end;
  if (Box.Shape=9) and (Box.FillColor<>clNone) then begin
    FCanvas.Brush.Style:=bsSolid; FCanvas.Brush.Color:=PaintColor(Box.FillColor);
    FCanvas.FillRect(Rect(X,Y,X+Box.W,Y+Box.H)); FCanvas.Brush.Style:=bsClear;
  end;
  if Box.CodeBackground then begin
    FCanvas.Brush.Style:=bsSolid; FCanvas.Brush.Color:=SourceBackgroundColor;
    FCanvas.FillRect(Rect(X,Y,X+Box.W,Y+Box.H)); FCanvas.Brush.Style:=bsClear;
  end;
  if Box.Shape=20 then begin
    if DisclosureVisible(Box,X,Y) then begin
      FCanvas.Pen.Color:=clGray;
      if Box.Art.AccentVariant<>0 then begin
        FCanvas.Pen.Style:=psDash; FCanvas.Line(X,Y+14,X+Box.W,Y+14); FCanvas.Pen.Style:=psSolid;
      end;
    end;
  end;
  if Box.Shape=24 then begin
    for I:=0 to Box.Children.Count-1 do begin
      Header:=TDraftBox(Box.Children[I]); if Header.Shape<>20 then Continue;
      if not DisclosureVisible(Header,X+Header.X,Y+Header.Y) then Break;
      Ink:=Rect(X,Y,X+Box.W,Y+Box.H);
      if Header.Art.AccentVariant=0 then Ink.Bottom:=Y+Header.Y+1;
      FCanvas.Pen.Color:=clGray; FCanvas.Pen.Style:=psDash; FCanvas.Rectangle(Ink); FCanvas.Pen.Style:=psSolid;
      Break;
    end;
  end;
  if Box.Shape=19 then begin DrawEditorSeparator(FCanvas,Rect(X,Y,X+Box.W,Y+Box.H),Box.Text); Exit; end;
  if Box.Shape=16 then begin Box.Art.Generated.Draw(FCanvas,Rect(X,Y,X+Box.W,Y+Box.H)); Exit; end;
  if Box.Shape=12 then begin
    FCanvas.Pen.Color:=PaintColor(Box.Color);
    if Box is TSourceRow then begin
      FCanvas.Line(X,Y,X,Y+Box.H+1); FCanvas.Line(X+Box.W-1,Y,X+Box.W-1,Y+Box.H+1);
      if TSourceRow(Box).First then FCanvas.Line(X,Y,X+Box.W,Y);
      if TSourceRow(Box).Last then FCanvas.Line(X,Y+Box.H-1,X+Box.W,Y+Box.H-1);
    end else FCanvas.Rectangle(X,Y,X+Box.W,Y+Box.H);
  end;
  if Box.Shape=21 then begin
    { Paint one frame. Separate rounded title and body frames leave square
      corners and a double rule at the title join. Arc values are diameters. }
    FCanvas.Pen.Style:=psClear; FCanvas.Brush.Style:=bsSolid;
    FCanvas.Brush.Color:=PaintColor(Box.Color);
    FCanvas.RoundRect(X,Y,X+Box.W,Y+Box.H,Box.Art.AccentWidth,Box.Art.AccentWidth);
    I:=Box.Art.AccentHeight;
    FCanvas.Brush.Color:=PaintColor(Box.FillColor);
    FCanvas.RoundRect(X+I,Y+I,X+Box.W-I,Y+Box.H-I,Box.Art.BoxInnerArc,Box.Art.BoxInnerArc);
    if (Box.Art.BoxTitleHeight>I) and (Box.Art.BoxTitleColor<>clNone) then begin
      FCanvas.Brush.Color:=PaintColor(Box.Art.BoxTitleColor);
      FCanvas.RoundRect(X+I,Y+I,X+Box.W-I,Y+Box.Art.BoxTitleHeight+Box.Art.BoxInnerArc,
        Box.Art.BoxInnerArc,Box.Art.BoxInnerArc);
      FCanvas.Brush.Color:=PaintColor(Box.Color);
      FCanvas.FillRect(Rect(X+I,Y+Box.Art.BoxTitleHeight-I,X+Box.W-I,Y+Box.Art.BoxTitleHeight));
      FCanvas.Brush.Color:=PaintColor(Box.FillColor);
      FCanvas.FillRect(Rect(X+I,Y+Box.Art.BoxTitleHeight,X+Box.W-I,
        Min(Y+Box.H-I-Box.Art.BoxInnerArc div 2,Y+Box.Art.BoxTitleHeight+Box.Art.BoxInnerArc+1)));
    end;
    FCanvas.Brush.Style:=bsClear; FCanvas.Pen.Style:=psSolid; FCanvas.Pen.Width:=1;
  end;
  if Box.Shape=15 then begin
    FCanvas.Pen.Color:=PaintColor(Box.Color); FCanvas.Pen.Width:=Max(1,Box.Art.AccentHeight);
    FCanvas.Rectangle(X,Y,X+Box.W,Y+Box.H); FCanvas.Pen.Width:=1;
  end;
  if Box.Shape=18 then begin
    FCanvas.Pen.Color:=clGray; FCanvas.Pen.Width:=1;
    FCanvas.MoveTo(X+1,Y+Box.Baseline-2); FCanvas.LineTo(X+1,Y+Box.Baseline);
    FCanvas.LineTo(X+Box.W-1,Y+Box.Baseline); FCanvas.LineTo(X+Box.W-1,Y+Box.Baseline-2); Exit;
  end;
  if Box.Shape=17 then begin
    FCanvas.Pen.Color:=PaintColor(clGray); I:=X+8;
    FCanvas.MoveTo(I,Y+2); FCanvas.LineTo(I,Y+Box.H-2);
    FCanvas.MoveTo(X+2,Y+2); FCanvas.LineTo(X+14,Y+2);
    FCanvas.MoveTo(X+2,Y+Box.H-2); FCanvas.LineTo(X+14,Y+Box.H-2);
    if Box.H>=20 then begin
      FCanvas.Polyline([Point(I-3,Y+7),Point(I,Y+2),Point(I+3,Y+7)]);
      FCanvas.Polyline([Point(I-3,Y+Box.H-7),Point(I,Y+Box.H-2),Point(I+3,Y+Box.H-7)]);
    end;
  end;
  if Box.Shape=13 then begin
    FCanvas.Pen.Color:=PaintColor(clGray);
    I:=Y+Box.Baseline-2;
    FCanvas.Polyline([Point(X+Box.W-2,Y+Max(2,Box.Baseline div 3)),Point(X+Box.W-2,I),Point(X+2,I)]);
    FCanvas.Polyline([Point(X+5,I-3),Point(X+2,I),Point(X+5,I+3)]); Exit;
  end;
  if Box.Shape=14 then begin
    FCanvas.Pen.Color:=PaintColor(Box.Color);
    FCanvas.MoveTo(X+Round(Box.TextEm*0.06),Y+Box.Baseline);
    FCanvas.LineTo(X+Box.W,Y+Box.Baseline); Exit;
  end;
  if Box.Cached and (FSurface<>nil) and (FPicture<>nil) then
  begin
    FSurface.DrawRegion(FCanvas,Rect(X,Y,X+Box.Art.ImageWidth,Y+Box.H),Box.Art.ImageBounds,FPicture);
    Exit;
  end;
  if (Box.Children.Count=0) and ((Box.Text<>'') or (Box.GlyphText<>'')) and
     not (Box.Shape in [5,8,9,10,11]) and not Box.TextRun.Valid then
  begin
    SelectBoxFont(Box); FCanvas.Font.Color:=PaintColor(Box.Color);
    FCanvas.Brush.Style:=bsClear;
    if Box.CodeText then begin
      T:=Y; if FCanvas.GetTextMetrics(Metrics) then T:=Y+Box.Baseline-Metrics.Ascender;
      PaintSourceLine(FCanvas,X,T,Box.Text,Box.Stops,Box.CodeComment);
    end else if Box.GlyphText<>'' then DrawText(Box.GlyphText,X) else DrawText(Box.Text,X);
  end;
  if Box.TextRun.Valid then begin
    Em:=MeasureEm(Box.Size); if Box.TextEm>0 then Em:=Box.TextEm;
    if not OutlinesReady(Box) then begin
      SelectBoxFont(Box);
      FCanvas.Font.Color:=PaintColor(Box.Color); DrawText(Box.Text,X);
    end else for J:=0 to High(Box.TextRun.Glyphs) do begin
      G:=Box.TextRun.Glyphs[J]; GlyphIndex:=G.Outline-1;
      if GlyphIndex<0 then Continue;
      WidthScale:=GlyphWidthScale(Box,G,GlyphIndex);
      Ink:=TeXGlyphInkBounds(GlyphIndex,X+Round(G.X*Em),Y+Box.Baseline-Round(G.Y*Em),Em,WidthScale);
      DrawTeXGlyph(FCanvas,GlyphIndex,Ink,PaintColor(Box.Color),Em,WidthScale);
    end;
  end;
  if Box.Hyphenated then begin
    GlyphIndex:=-1;
    if Box.TextRun.Valid then GlyphIndex:=TextGlyph(Box,45);
    if GlyphIndex>=0 then begin
      Em:=MeasureEm(Box.Size); if Box.TextEm>0 then Em:=Box.TextEm;
      Ink:=TeXGlyphInkBounds(GlyphIndex,X+Box.W,Y+Box.Baseline,Em);
      DrawTeXGlyph(FCanvas,GlyphIndex,Ink,PaintColor(Box.Color),Em);
    end else begin
      SelectBoxFont(Box);
      FCanvas.Font.Color:=PaintColor(Box.Color); DrawText('-',X+Box.W);
    end;
  end;
  if Box.Shape=11 then begin
    Em:=MeasureEm(Box.Size); if Box.TextEm>0 then Em:=Box.TextEm;
    Ink:=TeXGlyphInkBounds(Box.Glyph,X,Y+Box.Baseline,Em);
    DrawTeXGlyph(FCanvas,Box.Glyph,Ink,PaintColor(Box.Color),Em);
  end;
  if Box.Shape=8 then begin
    Em:=MeasureEm(Box.Size); if Box.TextEm>0 then Em:=Box.TextEm;
    Ink:=TeXGlyphInkBounds(Box.Glyph,X,Y+Box.Baseline,Em);
    if not DrawTeXGlyph(FCanvas,Box.Glyph,Ink,PaintColor(Box.Color),Em) then begin
      FCanvas.Font.Name:=MathFallbackFont; FCanvas.Font.Size:=Box.Size;
      FCanvas.Font.Color:=PaintColor(Box.Color); FCanvas.TextOut(X,Y,Box.Text);
    end;
  end;
  if Box.Shape=9 then begin
    { Paint connected shafts as paths. Separate one-pixel Line calls lose
      endpoints when a shallow curve is rounded to screen coordinates. }
    SetLength(Points,Length(Box.Lines)+1); I:=0;
    while I<Length(Box.Lines) do begin
      Stroke:=Box.Lines[I].Width; if Stroke<=0 then Stroke:=Max(1,Box.Art.AccentHeight);
      FCanvas.Pen.Width:=Stroke; N:=1; Points[0]:=Point(X+Box.Lines[I].A.X,Y+Box.Lines[I].A.Y);
      repeat
        Points[N]:=Point(X+Box.Lines[I].B.X,Y+Box.Lines[I].B.Y);
        if Points[N]<>Points[N-1] then Inc(N);
        J:=I; Inc(I);
      until (I>=Length(Box.Lines)) or (Box.Lines[I].A<>Box.Lines[J].B) or
        (Box.Lines[I].Width<>Box.Lines[J].Width);
      if N>1 then FCanvas.Polyline(Slice(Points,N));
    end;
    FCanvas.Pen.Width:=1;
  end;
  if (Box.Shape=23) and (Length(Box.Lines)>0) then begin
    SetLength(Points,Length(Box.Lines));
    for I:=0 to High(Points) do Points[I]:=Point(X+Box.Lines[I].A.X,Y+Box.Lines[I].A.Y);
    FCanvas.Pen.Width:=Max(1,Round(Box.TextEm));
    if Box.FillColor<>clNone then begin
      FCanvas.Brush.Style:=bsSolid; FCanvas.Brush.Color:=PaintColor(Box.FillColor); FCanvas.Polygon(Points);
    end else FCanvas.Polyline(Points);
    FCanvas.Brush.Style:=bsClear; FCanvas.Pen.Width:=1;
  end;
  if Box.Shape=10 then begin
    if (Box.Art.Image<>nil) and (Box.Art.Image.Raster<>nil) then Box.Art.Image.Raster.Prepare(Box.W,Box.H,True);
    if (Box.Surface<>nil) and (Box.Surface.VectorDocument<>nil) then Box.Surface.DrawVector(FCanvas,Rect(X,Y,X+Box.W,Y+Box.H))
    else if (Box.Picture<>nil) and (Box.Picture.Width>0) then Box.Surface.Draw(FCanvas,Rect(X,Y,X+Box.W,Y+Box.H),Box.Picture)
    else begin
      FCanvas.Pen.Color:=clGray; FCanvas.Rectangle(X,Y,X+Box.W,Y+Box.H);
      FCanvas.Font.Name:=Box.FontName; FCanvas.Font.Size:=Box.Size; FCanvas.Font.Color:=clGray;
      FCanvas.TextRect(Rect(X,Y,X+Box.W,Y+Box.H),X+6,Y+6,'Image: '+Box.Text);
    end;
  end;
  if Box.Shape=6 then
  begin
    FCanvas.Pen.Color:=PaintColor(Box.Color); FCanvas.Pen.Width:=1;
    I:=Y+2;
    if Box.Children.Count>0 then I:=Y+TDraftBox(Box.Children[0]).Y+InkTop(TDraftBox(Box.Children[0]))-4;
    if (Box.Text='\hat') or (Box.Text='\widehat') or (Box.Text='\reallywidehat') then begin
      I:=Y+TDraftBox(Box.Children[0]).Y+InkTop(TDraftBox(Box.Children[0]))-Box.Art.AccentHeight-1;
      GlyphIndex:=ChooseTeXGlyph('hat'+IntToStr(Box.Art.AccentVariant));
      if not DrawTeXGlyph(FCanvas,GlyphIndex,Rect(X+(Box.W-Box.Art.AccentWidth) div 2,I,
        X+(Box.W-Box.Art.AccentWidth) div 2+Box.Art.AccentWidth,I+Box.Art.AccentHeight),PaintColor(Box.Color)) then
        FCanvas.Polyline([Point(X+(Box.W-Box.Art.AccentWidth) div 2,I+Box.Art.AccentHeight),
          Point(X+Box.W div 2,I),Point(X+(Box.W+Box.Art.AccentWidth) div 2,I+Box.Art.AccentHeight)]);
    end
    else if (Box.Text='\check') or (Box.Text='\breve') then
      FCanvas.Polyline([Point(X,I),Point(X+Box.W div 2,I+3),Point(X+Box.W,I)])
    else if (Box.Text='\tilde') or (Box.Text='\widetilde') then
      FCanvas.Polyline([Point(X,I+2),Point(X+Box.W div 3,I),Point(X+2*Box.W div 3,I+3),Point(X+Box.W,I+1)])
    else if (Box.Text='\dot') or (Box.Text='\ddot') then
    begin
      I:=Y+TDraftBox(Box.Children[0]).Y+InkTop(TDraftBox(Box.Children[0]))-Box.Art.AccentHeight-1;
      if Box.Glyph>=0 then I:=Y+TDraftBox(Box.Children[0]).Y+InkTop(TDraftBox(Box.Children[0]))-
        Round((TeXGlyphMetrics[Box.Glyph].Above-0.430556)*MeasureEm(Box.Size));
      if not DrawTeXGlyph(FCanvas,Box.Glyph,Rect(X+(Box.W-Box.Art.AccentWidth) div 2+Box.Art.LeftWidth,I,
          X+(Box.W-Box.Art.AccentWidth) div 2+Box.Art.LeftWidth+Box.Art.AccentWidth,I+Box.Art.AccentHeight),PaintColor(Box.Color)) then begin
        FCanvas.Brush.Color:=PaintColor(Box.Color); FCanvas.Brush.Style:=bsSolid;
        if Box.Text='\dot' then FCanvas.Ellipse(X+Box.W div 2-1,I,X+Box.W div 2+2,I+Box.Art.AccentHeight)
        else begin
          FCanvas.Ellipse(X+Box.W div 2-3,I,X+Box.W div 2-1,I+Box.Art.AccentHeight);
          FCanvas.Ellipse(X+Box.W div 2+1,I,X+Box.W div 2+3,I+Box.Art.AccentHeight);
        end;
        FCanvas.Brush.Style:=bsClear;
      end;
    end
    else if (Box.Text='\acute') or (Box.Text='\grave') then
    begin if Box.Text='\acute' then FCanvas.Line(X+Box.W div 2-2,I+3,X+Box.W div 2+2,I) else FCanvas.Line(X+Box.W div 2-2,I,X+Box.W div 2+2,I+3); end
    else begin
      FCanvas.Line(X,I+1,X+Box.W,I+1);
      if Box.Text='\vec' then FCanvas.Polyline([Point(X+Box.W-4,I-1),Point(X+Box.W,I+1),Point(X+Box.W-4,I+3)]);
    end;
  end;
  if Box.Shape=7 then begin
    if Box.Leader>0 then begin
      Em:=MeasureEm(Box.Size);
      if Box.Leader=1 then begin
        FCanvas.Pen.Width:=Max(1,Round(Em*0.04)); FCanvas.Line(X,Y+Box.Baseline,X+Box.W,Y+Box.Baseline);
      end else begin
        Stroke:=Max(1,Round(Em*0.08)); N:=Max(1,Round(Em*0.44));
        FCanvas.Brush.Style:=bsSolid; FCanvas.Brush.Color:=PaintColor(Box.Color);
        I:=N div 2; while I+Stroke<=Box.W do begin
          FCanvas.Ellipse(X+I,Y+Box.Baseline-Stroke,X+I+Stroke,Y+Box.Baseline); Inc(I,N);
        end;
        FCanvas.Brush.Style:=bsClear;
      end;
    end;
    if HideEditingMarks or (Box.ID<0) then Exit;
    FCanvas.Pen.Color:=clGray; FCanvas.Pen.Width:=1;
    FCanvas.Line(X,Y+Box.Baseline+2,X+Box.W,Y+Box.Baseline+2);
    FCanvas.Line(X,Y+Box.Baseline-1,X,Y+Box.Baseline+4);
    FCanvas.Line(X+Box.W,Y+Box.Baseline-1,X+Box.W,Y+Box.Baseline+4);
  end;
  if Box.Shape=5 then
  begin
    FCanvas.Pen.Color:=PaintColor(Box.Color); FCanvas.Pen.Width:=Max(1,Round(MeasureEm(Box.Size)*0.065));
    I:=Pos(#1,Box.Text); Delimiter(Copy(Box.Text,1,I-1),True); Delimiter(Copy(Box.Text,I+1,MaxInt),False); FCanvas.Pen.Width:=1;
  end;
  if Box.Shape=4 then begin
    FCanvas.Pen.Color:=clGray; FCanvas.Pen.Width:=1;
    Delimiter('\{',True); Delimiter('\}',False);
    FCanvas.Pen.Color:=PaintColor(Box.Color);
  end;
  if Box.Shape=3 then
  begin
    FCanvas.Pen.Color:=clGray; FCanvas.Pen.Style:=psDot;
    FCanvas.Rectangle(X+2,Y+2,X+Box.W-2,Y+Box.H-2);
    FCanvas.Pen.Style:=psSolid; FCanvas.Pen.Color:=PaintColor(Box.Color);
  end;
  if Box.Shape=1 then
  begin
    I:=Box.Art.RuleY;
    FCanvas.Pen.Width:=Box.Art.AccentHeight;
    FCanvas.MoveTo(X+Box.Art.LeftWidth,Y+I); FCanvas.LineTo(X+Box.W-Box.Art.RightWidth,Y+I);
    FCanvas.Pen.Width:=1;
  end;
  if Box.Shape=2 then
  begin
    I:=X+Box.Art.RuleY; T:=Y+Box.Art.LeftWidth;
    if not DrawTeXGlyph(FCanvas,Box.Glyph,Rect(I,T,I+Box.Art.AccentWidth,T+Box.Art.AccentHeight),PaintColor(Box.Color)) then begin
      FCanvas.Polyline([Point(I,T+Box.Art.AccentHeight*3 div 5),
        Point(I+Box.Art.AccentWidth div 5,T+Box.Art.AccentHeight div 2),
        Point(I+Box.Art.AccentWidth*2 div 5,T+Box.Art.AccentHeight-1),
        Point(I+Box.Art.AccentWidth,T)]);
    end;
    FCanvas.Pen.Width:=Max(1,Round(MeasureEm(Box.Size)*0.04));
    I:=TDraftBox(Box.Children[0]).X;
    FCanvas.Line(X+I-1,Y+Box.Art.LeftWidth,X+Box.W,Y+Box.Art.LeftWidth); FCanvas.Pen.Width:=1;
  end;
  if Box.ClipChildren then begin
    FCanvas.SaveHandleState;
    try
      IntersectClipRect(FCanvas.Handle,X,Y,X+Box.W,Y+Box.H);
      for I:=0 to Box.Children.Count-1 do DrawBox(TDraftBox(Box.Children[I]),X,Y);
    finally FCanvas.RestoreHandleState; end;
  end else for I:=0 to Box.Children.Count-1 do DrawBox(TDraftBox(Box.Children[I]),X,Y);
  finally PreserveColors:=SavedColors; end;
end;
procedure TParagraphDraft.PaintSourceControls(Canvas:TCanvas; OffsetX:Integer; OffsetY:Integer);
var Toggle:TDraftSourceToggle; R:TRect;
begin
  BuildSourceMap;
  for Toggle in FSourceToggles do if SourceControlVisible(Toggle) then begin
    R:=Toggle.Bounds; Types.OffsetRect(R,OffsetX,OffsetY);
    DrawSourceDisclosure(Canvas,R,Toggle.Expanded);
  end;
end;
procedure TParagraphDraft.Paint(Canvas:TCanvas; Surface:TPreviewSurface; Picture:TPicture; OffsetX:Integer; OffsetY:Integer; DrawControls:Boolean; Fragment:TDraftBox);
var BrushColor:TColor; BrushStyle:TBrushStyle;
begin
  BrushColor:=Canvas.Brush.Color; BrushStyle:=Canvas.Brush.Style;
  FSurface:=Surface; FPicture:=Picture; FCanvas:=Canvas; FPaintClip:=Canvas.ClipRect;
  FPaintOrigin:=Point(OffsetX,OffsetY);
  Canvas.Font.Color:=InkColor; Canvas.Brush.Style:=bsClear;
  Canvas.Pen.Color:=InkColor; Canvas.Pen.Width:=1;
  try
    if Fragment=nil then Fragment:=FRoot;
    if Fragment<>nil then DrawBox(Fragment,OffsetX,OffsetY);
    if DrawControls then PaintSourceControls(Canvas,OffsetX,OffsetY);
  finally
    Canvas.Brush.Color:=BrushColor; Canvas.Brush.Style:=BrushStyle;
  end;
end;
end.
