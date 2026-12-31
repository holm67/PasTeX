unit PagedView;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Forms, Controls, ExtCtrls, Graphics, Types,
  MathEditor, TeXDocument, TeXContext, PreviewImage, NativePagination, NativeFloats, SourceRanges,
  DraftLayout, MathModel, TeXMacros, NativePageStyle, PageExpansion;
type
  TPagedEditor=class;
  TPageText=class(TMathEditor)
  private
    FContinuations:array of TPreviewPanel;
    procedure HideContinuations;
  protected
    function GetMouseCapture:Boolean; override;
    procedure MouseDown(Button:TMouseButton; Shift:TShiftState; X,Y:Integer); override;
    procedure MouseMove(Shift:TShiftState; X,Y:Integer); override;
  public
    Host:TPagedEditor;
    procedure Invalidate; override;
  end;
  TNativePage=class(TPreviewPanel)
  private
    FStyle:TPageFurniture;
    FRows:array[0..5] of TParagraphDraft;
    FTrees:array[0..5] of TMathNode;
    FPreamble,FDirectory,FEngine:string;
    FRegistry:TMacroRegistry;
    FLeft,FTop,FWidth,FBody,FRuleWidth,FRuleInset:Integer;
    FRotated:Boolean;
    FScale:Double;
    procedure DrawRow(Target:TCanvas; Index,Baseline:Integer; Offset:TPoint);
  protected
    procedure Paint; override;
  public
    destructor Destroy; override;
    procedure ReleaseRenderCache;
    procedure PaintFurniture(Target:TCanvas; Offset:TPoint);
    procedure Configure(const Preamble,Directory,Engine:string; Registry:TMacroRegistry;
      const Style:TPageFurniture; Scale:Double; TextLeft,TextTop,TextWidth,TextHeight:Integer; Rotated:Boolean);
  end;
  TPagedEditor=class(TPanel)
  private
    FDocument:TTeXDocument;
    FContext:TTeXContext;
    FDeclarationRevision:QWord;
    FFurnitureRegistry:TMacroRegistry;
    FDirectory,FEngine,FCaptionKey:string;
    FProjectHeader,FProjectAfter,FHeader:string;
    FContextDelta:Integer;
    FSourceFont:TFont;
    FOnChange,FOnSelectionChange:TNotifyEvent;
    FOnGeneratedAction:TGeneratedActionEvent;
    FOnSourceLink:TSourceLinkEvent;
    FZoomPercent:Integer; FFitWidth,FFitPage,FReadOnly,FLoading,FPlacing,FUpdatingViewport:Boolean;
    FViewportQueued,FViewportDirty,FEvictionQueued:Boolean;
    FViewport:TRect;
    FLastCaretBlock,FLastCaret:Integer;
    FSelectionAnchor,FSelectionFocus,FChangedBlock:Integer;
    FSelecting,FApplyingSelection,FHandlingInput:Boolean;
    FGestureDelta:TPoint;
    FPagePass,FNextMeasure:Integer;
    FResolving,FPendingMap:Boolean;
    FBlock:Integer;
    FSheetBounds:array[Boolean] of TRect;
    FTextBounds:array[TPageKind] of TRect;
    FSheetKinds:set of TPageKind;
    FColumnRule:Integer;
    FDesign:TPageDesign;
    FScale:Double;
    FContextDue,FReblockDue,FLastUndo:QWord;
    FReblockOffset:Integer;
    FTimer:TTimer;
    FScroll:TScrollBox;
    FMeasure:TMathEditor;
    FPages:array of TNativePage;
    FPageStyles:array of record
      Bounds:TRect;
      Setup,Here:string;
      Marks:TPageMarks;
      Extra,RuleWidth,RuleInset:Integer;
      Rotated:Boolean;
    end;
    FSourceBoundaries:TSourceBoundaries;
    FFoldedSources:TSourceRanges;
    FBoundaryPanels:array of TPreviewPanel;
    FOnBoundaryClick:TMouseEvent;
    FBlocks:array of record
      Panel:TPreviewPanel;
      Editor:TPageText;
      Base,Flow:TPageBlock;
      Parts:TPageParts;
      ViewTop,ViewBottom:Integer;
      Measured,Estimated,Folded:Boolean;
      Kind:TPageKind;
      Alignment:QWord;
      DeclarationOffset:Integer;
      ContextSource:string;
      PageStyle,ThisPageStyle:string;
    end;
    FHistory:TDocumentHistory;
    FUndoBlock,FUndoCaret:Integer;
    procedure RememberEdit(Typing:Boolean=False);
    procedure Poll(Sender:TObject);
    procedure ViewportChanged(Sender:TObject);
    procedure RefreshViewport(Data:PtrInt);
    function SizePaper:Integer;
    procedure LayoutPages(Sender:TObject);
    procedure LayoutBoundaries(var Flow:TPageBlocks; var PageExtra:TPageShifts; const Slots:TPageSlots;
      const SheetTops,SlotTops:TPageShifts; out Projection:TColumnProjection);
    procedure BoundaryClick(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
    procedure EditorChanged(Sender:TObject);
    procedure EditorLayout(Sender:TObject);
    procedure EditorBackground(Sender:TObject);
    procedure History(Sender:TObject);
    procedure Redo(Sender:TObject);
    procedure SelectionChanged(Sender:TObject);
    procedure ApplySelection(Editor:TMathEditor; Index:Integer);
    procedure DocumentGesture(Sender:TObject; Position:TPoint; Phase:Integer; Shift:TShiftState);
    procedure DocumentKey(Sender:TObject; Key:Word; Shift:TShiftState; var Handled:Boolean);
    procedure DocumentText(Sender:TObject; const Value:string; var Handled:Boolean);
    function BlockAt(const Position:TPoint; out Part:Integer):Integer;
    function CrossSelection:Boolean;
    procedure ReplaceSelection(const Value:string);
    procedure GeneratedAction(Sender:TObject; const Command:string; Target:Integer; Configure:Boolean);
    procedure ParagraphBreak(Sender:TObject);
    procedure Boundary(Sender:TObject; Direction:Integer; Merge:Boolean);
    procedure SetActive(Index:Integer);
    procedure Configure(Editor:TMathEditor; Index:Integer);
    function BlockWidth(Index:Integer):Integer;
    function EditorNeeded(Index:Integer):Boolean;
    function MeasureBlock(Index:Integer; Deadline:QWord=0):Boolean;
    procedure MeasureOnIdle(Sender:TObject; var Done:Boolean);
    procedure ResolveViewport;
    function ReusePageLines(Index:Integer):Boolean;
    procedure FitEditor(Index:Integer);
    procedure FitContinuations(Index:Integer);
    procedure ClipToColumn(var Bounds:TRect; RightSide:Boolean);
    function ColumnBounds(Index,Part:Integer):TRect;
    function EditorOrigin(Index,Part:Integer):TPoint;
    function CaretPosition(Index:Integer):TPoint;
    procedure ConfigurePaper(Index:Integer);
    procedure UpdateVisible;
    procedure QueueEviction;
    procedure EvictEditors(Data:PtrInt);
    procedure ClearBlocks;
    function EditorIndex(Sender:TObject):Integer;
    function BlockOffset(Index:Integer):Integer;
    procedure LocateOffset(Offset:Integer; out Index,Local:Integer);
    function BodyEnd:Integer;
    procedure ResetBlocks(Offset:Integer);
    procedure UpdateContext;
    function GetEditor:TMathEditor;
    function GetPageCount:Integer;
  public
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
    procedure Load(const Value,Directory,Engine:string; SharedHistory:TDocumentHistory=nil;
      const ProjectHeader:string=''; const ProjectAfter:string='');
    procedure SetSourceBoundaries(const Boundaries:TSourceBoundaries; const Folded:TSourceRanges);
    procedure ConfigureSourceFont(SourceFont:TFont);
    function UpdatePreamble(const Value,Engine:string; const ProjectHeader:string=''; const ProjectAfter:string=''):Boolean;
    procedure ActivateBlock(Index,Offset:Integer);
    function ParagraphEditor(Index:Integer):TMathEditor;
    function PagePanel(Number:Integer):TNativePage;
    function Source:string;
    function BlockCount:Integer;
    function SourceOffset:Integer;
    procedure GetSourceSelection(out Anchor,Focus:Integer);
    procedure SetSourceSelection(Anchor,Focus:Integer; Activate:Boolean=True);
    function SelectedSourceRanges:TSourceRanges;
    procedure ReplaceSource(const Value:string; Anchor,Focus:Integer);
    procedure RevealOffset(Offset:Integer);
    procedure RevealPage(Number:Integer);
    function ViewOffset:Integer;
    procedure SetZoom(Percent:Integer; FitWidth:Boolean; FitPage:Boolean=False);
    function ScalePercent:Integer;
    function CurrentPage:Integer;
    function Paginating:Boolean;
    procedure Undo;
    procedure RedoEdit;
    procedure RestoreHistory(Undoing:Boolean; Steps:Integer);
    procedure CopyChangesTo(Document:TTeXDocument);
    procedure Recompile(const Engine:string='');
    property VisualEditor:TMathEditor read GetEditor;
    property EditingBlock:Integer read FBlock;
    property PageCount:Integer read GetPageCount;
    property ScrollBox:TScrollBox read FScroll;
    property ReadOnly:Boolean read FReadOnly write FReadOnly;
    property OnChange:TNotifyEvent read FOnChange write FOnChange;
    property OnSelectionChange:TNotifyEvent read FOnSelectionChange write FOnSelectionChange;
    property OnGeneratedAction:TGeneratedActionEvent read FOnGeneratedAction write FOnGeneratedAction;
    property OnSourceLink:TSourceLinkEvent read FOnSourceLink write FOnSourceLink;
    property OnBoundaryClick:TMouseEvent read FOnBoundaryClick write FOnBoundaryClick;
  end;
implementation
uses Math, LCLType, LMessages, IntfGraphics, GraphType, TeXDocumentMetrics, UITheme, EditorClipboard, ParagraphModel, ProseEditing, TeXBibliography;
type
  TColumnView=class(TPreviewPanel)
  private
    Editor:TPageText;
    Offset:TPoint;
  protected
    procedure Paint; override;
    procedure MouseDown(Button:TMouseButton; Shift:TShiftState; X,Y:Integer); override;
    procedure MouseMove(Shift:TShiftState; X,Y:Integer); override;
    procedure MouseUp(Button:TMouseButton; Shift:TShiftState; X,Y:Integer); override;
    procedure MouseLeave; override;
    procedure DblClick; override;
    function DoMouseWheel(Shift:TShiftState; WheelDelta:Integer; MousePos:TPoint):Boolean; override;
    procedure DoContextPopup(MousePos:TPoint; var Handled:Boolean); override;
  end;
  TPageViewport=class(TScrollBox)
  public
    OnViewportChange:TNotifyEvent;
    procedure ScrollBy(DeltaX,DeltaY:Integer); override;
  end;
procedure TPageViewport.ScrollBy(DeltaX,DeltaY:Integer);
begin
  inherited ScrollBy(DeltaX,DeltaY);
  if Assigned(OnViewportChange) then OnViewportChange(Self);
end;
procedure TPageText.MouseDown(Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
begin
  if (Button in [mbLeft,mbRight]) and (Host<>nil) then Host.SetActive(Tag);
  inherited MouseDown(Button,Shift,X,Y);
end;
procedure TPageText.MouseMove(Shift:TShiftState; X,Y:Integer);
begin
  inherited MouseMove(Shift,X,Y);
  if Host<>nil then Host.FitEditor(Tag);
end;
{$I pagecolumns.inc}
{$I pagefurniture.inc}
constructor TPagedEditor.Create(AOwner:TComponent);
begin
  inherited Create(AOwner); BevelOuter:=bvNone; Caption:=''; FFitWidth:=True; FZoomPercent:=100; FBlock:=-1;
  FSelectionAnchor:=-1; FSelectionFocus:=-1; FChangedBlock:=-1;
  FDocument:=TTeXDocument.Create; FContext:=TTeXContext.Create; FHistory:=FDocument.History;
  FFurnitureRegistry:=TMacroRegistry.Create;
  FContext.NativePageLayout:=True;
  FSourceFont:=TFont.Create;
  FScroll:=TPageViewport.Create(Self); FScroll.Parent:=Self; FScroll.Align:=alClient; FScroll.OnResize:=@LayoutPages;
  TPageViewport(FScroll).OnViewportChange:=@ViewportChanged;
  FScroll.VertScrollBar.Tracking:=True; FScroll.HorzScrollBar.Tracking:=True;
  FViewportDirty:=True;
  { The page range is explicit. Virtualized child visibility must not shrink it. }
  FScroll.AutoScroll:=False; FLastCaretBlock:=-1; FLastCaret:=-1;
  FMeasure:=TMathEditor.Create(Self); FMeasure.Parent:=Self; FMeasure.Visible:=False; FMeasure.ReadOnly:=True; FMeasure.DeferLayout:=True;
  FNextMeasure:=-1; Application.AddOnIdleHandler(@MeasureOnIdle);
  FTimer:=TTimer.Create(Self); FTimer.Interval:=80; FTimer.OnTimer:=@Poll; ApplyTheme(Self);
end;
destructor TPagedEditor.Destroy;
begin
  FLoading:=True; FTimer.Enabled:=False; FOnChange:=nil; FOnSelectionChange:=nil;
  Application.RemoveOnIdleHandler(@MeasureOnIdle);
  Application.RemoveAsyncCalls(Self); TPageViewport(FScroll).OnViewportChange:=nil;
  FScroll.OnResize:=nil; ClearBlocks;
  FContext.Free; FDocument.Free; FSourceFont.Free; FFurnitureRegistry.Free;
  inherited;
end;
procedure DetachPageEditor(Editor:TPageText);
begin
  if Editor=nil then Exit;
  Editor.Host:=nil; Editor.HideContinuations; Editor.OnChange:=nil; Editor.OnLayout:=nil; Editor.OnSelectionChange:=nil;
  Editor.OnParagraphBreak:=nil; Editor.OnBoundary:=nil; Editor.OnUndo:=nil; Editor.OnRedo:=nil;
  Editor.OnBackgroundPaint:=nil; Editor.OnGeneratedAction:=nil; Editor.OnSourceLink:=nil;
  Editor.OnDocumentGesture:=nil; Editor.OnDocumentKey:=nil; Editor.OnDocumentText:=nil;
  Editor.CancelSelectionDrag;
end;
procedure TPagedEditor.ClearBlocks;
var I:Integer; Editor:TPageText;
begin
  FBlock:=-1;
  for I:=0 to High(FBlocks) do begin
    if FBlocks[I].Panel=nil then Continue;
    Editor:=FBlocks[I].Editor; FBlocks[I].Editor:=nil;
    DetachPageEditor(Editor);
    if FHandlingInput then begin
      { A native key/mouse callback can still be using this editor's handle. }
      FBlocks[I].Panel.Visible:=False;
      Application.ReleaseComponent(FBlocks[I].Panel); FBlocks[I].Panel:=nil;
    end else FreeAndNil(FBlocks[I].Panel);
  end;
  FBlocks:=nil; FNextMeasure:=-1; FPendingMap:=False;
  FMeasure.ReleaseRenderCache;
end;
function TPagedEditor.EditorIndex(Sender:TObject):Integer;
var Index:Integer;
begin
  Result:=-1; if not (Sender is TPageText) then Exit;
  Index:=TPageText(Sender).Tag;
  if (Index>=0) and (Index<Length(FBlocks)) and (Index<FDocument.Blocks.Count) and
     (FBlocks[Index].Editor=Sender) then Result:=Index;
end;
function TPagedEditor.BlockOffset(Index:Integer):Integer;
begin Result:=FDocument.SourceOffset(Index,0); end;
procedure TPagedEditor.LocateOffset(Offset:Integer; out Index,Local:Integer);
begin FDocument.LocateOffset(Offset,Index,Local); end;
function TPagedEditor.BodyEnd:Integer;
begin Result:=BlockOffset(FDocument.Blocks.Count); end;
function TPagedEditor.Source:string;
begin Result:=FDocument.Source; end;
function TPagedEditor.BlockCount:Integer;
begin Result:=FDocument.Blocks.Count; end;
function TPagedEditor.GetPageCount:Integer;
begin Result:=Length(FPages); end;
function TPagedEditor.GetEditor:TMathEditor;
begin
  if (FBlock>=0) and (FBlock<Length(FBlocks)) and (FBlocks[FBlock].Editor<>nil) then Result:=FBlocks[FBlock].Editor else Result:=FMeasure;
end;
procedure TPagedEditor.ConfigureSourceFont(SourceFont:TFont);
var I:Integer; MetricsChanged:Boolean;
begin
  MetricsChanged:=(FSourceFont.Name<>SourceFont.Name) or (Abs(FSourceFont.Height)<>Abs(SourceFont.Height));
  FSourceFont.Assign(SourceFont); FMeasure.ConfigureSourceFont(SourceFont);
  for I:=0 to High(FBlocks) do begin
    if MetricsChanged then FBlocks[I].Measured:=False;
    if FBlocks[I].Editor<>nil then FBlocks[I].Editor.ConfigureSourceFont(SourceFont);
  end;
  if MetricsChanged and not FLoading then begin FPagePass:=0; LayoutPages(nil); end;
end;
procedure TPagedEditor.Load(const Value,Directory,Engine:string; SharedHistory:TDocumentHistory;
  const ProjectHeader,ProjectAfter:string);
var Index,Caret,Position:Integer;
begin
  Index:=FBlock; Caret:=VisualEditor.SourceCaret; Position:=FScroll.VertScrollBar.Position;
  FDirectory:=Directory; FEngine:=Engine; FDocument.ParseFile(Value);
  FProjectHeader:=ProjectHeader; FProjectAfter:=ProjectAfter;
  if SharedHistory=nil then begin FHistory:=FDocument.History; FHistory.Clear; end
  else FHistory:=SharedHistory;
  FContextDue:=0; FReblockDue:=0;
  if (Index>=0) and (Index<FDocument.Blocks.Count) then ResetBlocks(FDocument.SourceOffset(Index,Caret)) else ResetBlocks(0);
  SetPreviewScroll(FScroll,0,Position);
end;
function TPagedEditor.UpdatePreamble(const Value,Engine,ProjectHeader,ProjectAfter:string):Boolean;
var I,A,B,Delta:Integer; Editor:TMathEditor;
begin
  Result:=(Value<>FDocument.Preamble) or (Engine<>FEngine) or
    (FProjectHeader<>ProjectHeader) or (FProjectAfter<>ProjectAfter);
  if not Result then Exit;
  FProjectHeader:=ProjectHeader; FProjectAfter:=ProjectAfter;
  Delta:=Length(Value)-Length(FDocument.Preamble);
  if FSelectionAnchor>=0 then Inc(FSelectionAnchor,Delta);
  if FSelectionFocus>=0 then Inc(FSelectionFocus,Delta);
  if FReblockDue<>0 then Inc(FReblockOffset,Delta);
  FDocument.Preamble:=Value; FEngine:=Engine; FLoading:=True; FContextDue:=0;
  try
    UpdateContext;
    for I:=0 to High(FBlocks) do begin
      FBlocks[I].Measured:=False; Editor:=FBlocks[I].Editor; if Editor=nil then Continue;
      Configure(Editor,I);
      Editor.GetSourceSelection(A,B); Editor.LoadParagraph(FDocument.Blocks[I],nil); Editor.SetSourceSelection(A,B);
      if not EditorNeeded(I) then Editor.ReleaseRenderCache;
    end;
    LayoutPages(nil);
  finally FLoading:=False; end;
  if Assigned(FOnSelectionChange) then FOnSelectionChange(Self);
end;
procedure TPagedEditor.UpdateContext;
var I,DeclarationOffset:Integer; Block:string; Revision,AlignmentKey:QWord; ContextChanged,Presentation,TwoColumns:Boolean; NewKind:TPageKind;
begin
  FPagePass:=0;
  { Layout uses the master's coordinates. Selections and history use the child. }
  Revision:=FContext.LayoutRevision; FContext.Load(FDocument,FDirectory,FEngine,FProjectHeader,FProjectAfter);
  FHeader:=FDocument.Preamble; FContextDelta:=0;
  if FProjectHeader<>'' then begin
    FHeader:=FContext.StylePreamble; FContextDelta:=Length(FProjectHeader)-Length(FDocument.Preamble);
  end;
  ContextChanged:=Revision<>FContext.LayoutRevision;
  Revision:=FDocument.DeclarationRevision;
  ContextChanged:=ContextChanged or (FDeclarationRevision<>Revision); FDeclarationRevision:=Revision;
  FFurnitureRegistry.Load(FHeader,FDirectory,FEngine);
  if ContextChanged or (FDesign.Width[pkBody]=0) then FDesign:=PageDesign(FHeader,FEngine);
  Presentation:=FFurnitureRegistry.Presentation; FSheetKinds:=[]; TwoColumns:=FDesign.Paper.TwoColumns;
  for I:=0 to High(FBlocks) do begin
    { Retain hidden measurements on text-only edits. Recreating every visited
      editor here defeats cache eviction and makes typing slower after scrolling. }
    AlignmentKey:=FContext.ParagraphAlignmentKeyAt(BlockOffset(I)+FContextDelta);
    DeclarationOffset:=FDocument.DeclarationOffset(I);
    if ContextChanged or (FBlocks[I].DeclarationOffset<>DeclarationOffset) or (FBlocks[I].Alignment<>AlignmentKey) then FBlocks[I].Measured:=False;
    FBlocks[I].Alignment:=AlignmentKey;
    FBlocks[I].DeclarationOffset:=DeclarationOffset;
    Block:=FDocument.Blocks[I];
    NewKind:=FBlocks[I].Kind;
    if ContextChanged or (FBlocks[I].ContextSource<>Block) or
       ((NewKind in [pkColumn,pkWide])<>TwoColumns) then
      NewKind:=PageKind(Block,Presentation,TwoColumns);
    if FBlocks[I].Kind<>NewKind then begin
      FBlocks[I].Kind:=NewKind; FBlocks[I].Measured:=False;
    end;
    if FBlocks[I].ContextSource<>Block then begin
      FBlocks[I].ContextSource:=Block; FBlocks[I].Measured:=False;
      PageStyleCommands(Block,FBlocks[I].PageStyle,FBlocks[I].ThisPageStyle);
    end;
    FBlocks[I].Base.Kind:=FBlocks[I].Kind;
    if FBlocks[I].Folded then begin
      if TwoColumns then FBlocks[I].Base.Kind:=pkColumn else FBlocks[I].Base.Kind:=pkBody;
    end
    else Include(FSheetKinds,FBlocks[I].Kind);
    if EditorNeeded(I) then begin
      if IsGeneratedTeXBlock(Block) then FBlocks[I].Editor.InvalidateContext;
      Configure(FBlocks[I].Editor,I);
      if FBlocks[I].Editor.LayoutPending then FBlocks[I].Measured:=False;
    end;
  end;
end;
procedure TPagedEditor.ResetBlocks(Offset:Integer);
var I,Index,Local:Integer;
begin
  FLoading:=True;
  try
    ClearBlocks; FSelectionAnchor:=-1; FSelectionFocus:=-1; FSelecting:=False;
    FCaptionKey:=''; FLastCaretBlock:=-1; FLastCaret:=-1;
    FChangedBlock:=-1; FLastUndo:=0; SetLength(FBlocks,FDocument.Blocks.Count);
    FTextBounds[pkBody]:=Rect(0,0,0,0); UpdateContext; LayoutPages(nil);
    if Length(FBlocks)>0 then begin
      LocateOffset(Offset,Index,Local);
      SetActive(Index); VisualEditor.SetSourceCaret(Local);
    end else begin
      for I:=0 to High(FPages) do FPages[I].Free;
      FPages:=nil; FPageStyles:=nil; FScroll.VertScrollBar.Range:=0; FScroll.HorzScrollBar.Range:=0;
      SetPreviewScroll(FScroll,0,0);
    end;
  finally FLoading:=False; end;
end;
procedure TPagedEditor.Configure(Editor:TMathEditor; Index:Integer);
var WidthAtDesign:Integer;
begin
  Editor.PagedEditing:=True; Editor.SetContext(FHeader,FDirectory,FEngine,'',False);
  WidthAtDesign:=FDesign.Width[FBlocks[Index].Base.Kind];
  if Editor=FMeasure then begin
    Editor.SetPageMeasure(0,FBlocks[Index].Base.Columns.Target);
    Editor.TextAreaWidth:=WidthAtDesign; Editor.PreviewZoom:=PageDesignScale;
  end else begin
    Editor.SetPageMeasure(WidthAtDesign,FBlocks[Index].Base.Columns.Target);
    Editor.TextAreaWidth:=BlockWidth(Index);
    Editor.PreviewZoom:=FScale;
  end;
  Editor.SetParagraphContext(FDocument,Index,FContext,FFoldedSources);
end;
function TPagedEditor.BlockWidth(Index:Integer):Integer;
begin
  Result:=FTextBounds[FBlocks[Index].Base.Kind].Width;
end;
function TPagedEditor.EditorNeeded(Index:Integer):Boolean;
begin
  Result:=(FBlocks[Index].Editor<>nil) and ((Index=FBlock) or FBlocks[Index].Panel.Visible or
    FBlocks[Index].Editor.PageSourcesExpanded or FBlocks[Index].Editor.DefinitionSourceEditing);
end;
function TPagedEditor.MeasureBlock(Index:Integer; Deadline:QWord):Boolean;
var Editor:TMathEditor;
begin
  FBlocks[Index].Base.Kind:=FBlocks[Index].Kind;
  Editor:=nil; if EditorNeeded(Index) then Editor:=FBlocks[Index].Editor;
  if Editor<>nil then begin Configure(Editor,Index); Editor.Width:=BlockWidth(Index); end;
  if (Editor=nil) or Editor.PageSourcesExpanded then begin
    Editor:=FMeasure; Configure(Editor,Index); Editor.Width:=BlockWidth(Index);
    Editor.LoadParagraph(FDocument.Blocks[Index],nil);
  end;
  if Editor<>FMeasure then Deadline:=0;
  Result:=Editor.MeasurePageBlock(FBlocks[Index].Base,Deadline);
  if not Result then Exit;
  FBlocks[Index].Folded:=Editor.SourceFolded;
  if FBlocks[Index].Folded then begin
    FBlocks[Index].Base.NativeHeight:=0; FBlocks[Index].Base.Lines:=nil;
    FBlocks[Index].Base.Spaces:=nil;
    FBlocks[Index].Base.Contributions:=nil;
    FBlocks[Index].Base.TrailingSpace:=Default(TPageSpace);
    FBlocks[Index].Base.Kind:=pkBody;
  end;
  if FFurnitureRegistry.Presentation and (Length(FBlocks[Index].Base.Lines)=0) then FBlocks[Index].Base.NativeHeight:=0;
  FBlocks[Index].Measured:=True;
  ReadPageFloat(FDocument.Blocks[Index],FBlocks[Index].Base.FloatKind,FBlocks[Index].Base.Placement);
end;
function TPagedEditor.Paginating:Boolean;
begin Result:=FNextMeasure>=0; end;
procedure TPagedEditor.MeasureOnIdle(Sender:TObject; var Done:Boolean);
var Deadline:QWord; I:Integer;
begin
  if not Paginating or FLoading or FPlacing or FUpdatingViewport or FResolving or FHandlingInput or
     FSelecting or FApplyingSelection or (FContextDue<>0) or (FReblockDue<>0) or not Showing or
     VisualEditor.MouseSelecting then Exit;
  Deadline:=GetTickCount64+8;
  while FNextMeasure<Length(FBlocks) do begin
    I:=FNextMeasure;
    if not FBlocks[I].Measured and not MeasureBlock(I,Deadline) then begin Done:=False; Exit; end;
    Inc(FNextMeasure);
    if GetTickCount64>=Deadline then begin Done:=False; Exit; end;
  end;
  LayoutPages(nil);
  if Paginating then Done:=False;
end;
procedure TPagedEditor.ResolveViewport;
var I,First,Last,Pass:Integer; Reposition:Boolean;
begin
  { A scroll can outrun idle pagination. Resolve the new reading area
    before positioning any controls and keep the current paragraph anchored. }
  FResolving:=True;
  try
    for Pass:=1 to 3 do begin
      First:=FScroll.VertScrollBar.Position-FScroll.ClientHeight div 2;
      Last:=First+2*FScroll.ClientHeight; Reposition:=False;
      for I:=0 to High(FBlocks) do with FBlocks[I] do
        if Estimated and (ViewTop<=Last) and (ViewBottom>=First) then begin
          if not Measured then MeasureBlock(I);
          Reposition:=True;
        end;
      if not Reposition then Break;
      LayoutPages(nil);
    end;
  finally FResolving:=False; end;
end;
function TPagedEditor.ParagraphEditor(Index:Integer):TMathEditor;
var Editor:TPageText;
begin
  if (Index<0) or (Index>High(FBlocks)) then Exit(nil);
  if FBlocks[Index].Estimated and not (FPlacing or FUpdatingViewport or FResolving) then begin
    if not FBlocks[Index].Measured then MeasureBlock(Index);
    LayoutPages(nil);
  end;
  Editor:=FBlocks[Index].Editor;
  if Editor=nil then begin
    { A paragraph keeps only its geometry until it needs a control. }
    FBlocks[Index].Panel:=TPreviewPanel.Create(Self);
    with FBlocks[Index].Panel do begin
      Visible:=False; BevelOuter:=bvNone; Color:=PaperColor; Parent:=FScroll;
    end;
    Editor:=TPageText.Create(FBlocks[Index].Panel); FBlocks[Index].Editor:=Editor;
    Editor.Host:=Self; Editor.Tag:=Index; Editor.Name:='NativeParagraph'+IntToStr(Index); Editor.Parent:=FBlocks[Index].Panel;
    Editor.ReadOnly:=True; Editor.ConfigureSourceFont(FSourceFont); Configure(Editor,Index);
    Editor.Width:=BlockWidth(Index); Editor.LoadParagraph(FDocument.Blocks[Index],nil);
    Editor.OnChange:=@EditorChanged; Editor.OnLayout:=@EditorLayout; Editor.OnSelectionChange:=@SelectionChanged;
    Editor.OnParagraphBreak:=@ParagraphBreak; Editor.OnBoundary:=@Boundary; Editor.OnUndo:=@History; Editor.OnRedo:=@Redo;
    Editor.OnBackgroundPaint:=@EditorBackground;
    Editor.OnGeneratedAction:=@GeneratedAction;
    Editor.OnSourceLink:=FOnSourceLink;
    Editor.OnDocumentGesture:=@DocumentGesture; Editor.OnDocumentKey:=@DocumentKey; Editor.OnDocumentText:=@DocumentText;
    Editor.PopupMenu:=PopupMenu;
    ApplySelection(Editor,Index);
  end else Configure(Editor,Index);
  Editor.ConfigurePageLayout(FBlocks[Index].Flow.Shifts,Max(0,FBlocks[Index].Flow.Height));
  { Visible cards may retain their height after evicting drawing data. Restore
    the layout before sizing margin notes and other content outside the body. }
  Editor.NativeHeight;
  FitEditor(Index); Result:=Editor;
end;
procedure TPagedEditor.SetActive(Index:Integer);
begin
  if (Index<0) or (Index>High(FBlocks)) then Exit;
  if (FBlock>=0) and (FBlock<>Index) and (FBlocks[FBlock].Editor<>nil) then begin
    FBlocks[FBlock].Editor.FinishCommand; FBlocks[FBlock].Editor.FinishEmptyScript(True);
    FBlocks[FBlock].Editor.FinishDefinitionEdit; FBlocks[FBlock].Editor.ReadOnly:=True; FBlocks[FBlock].Editor.Invalidate;
  end;
  FBlock:=Index; ParagraphEditor(Index).ReadOnly:=FReadOnly;
  FBlocks[Index].Panel.Visible:=not FBlocks[Index].Folded;
end;
procedure TPagedEditor.ActivateBlock(Index,Offset:Integer);
begin
  FSelectionAnchor:=-1; FSelectionFocus:=-1;
  SetActive(Index); if FBlock<>Index then Exit;
  FLastCaretBlock:=-1;
  VisualEditor.SetSourceCaret(Offset);
  Offset:=BlockOffset(Index)+VisualEditor.SourceCaret; SetSourceSelection(Offset,Offset);
  if VisualEditor.CanFocus then VisualEditor.SetFocus; SelectionChanged(VisualEditor);
end;
procedure TPagedEditor.SetSourceBoundaries(const Boundaries:TSourceBoundaries; const Folded:TSourceRanges);
var I:Integer; Same:Boolean; Panel:TPreviewPanel;
begin
  Same:=Length(Boundaries)=Length(FSourceBoundaries);
  if Same then for I:=0 to High(Boundaries) do
    if (Boundaries[I].Offset<>FSourceBoundaries[I].Offset) or
       (Boundaries[I].Caption<>FSourceBoundaries[I].Caption) or
       (Boundaries[I].Path<>FSourceBoundaries[I].Path) or
       (Boundaries[I].Ending<>FSourceBoundaries[I].Ending) then begin Same:=False; Break; end;
  Same:=Same and (Length(Folded)=Length(FFoldedSources));
  if Same then for I:=0 to High(Folded) do
    if (Folded[I].Start<>FFoldedSources[I].Start) or (Folded[I].Finish<>FFoldedSources[I].Finish) then begin Same:=False; Break; end;
  if Same then Exit;
  FSourceBoundaries:=Copy(Boundaries); FFoldedSources:=Copy(Folded);
  for I:=0 to High(FBlocks) do begin
    FBlocks[I].Measured:=False;
    if FBlocks[I].Editor<>nil then Configure(FBlocks[I].Editor,I);
  end;
  while Length(FBoundaryPanels)>Length(Boundaries) do begin
    FBoundaryPanels[High(FBoundaryPanels)].Free; SetLength(FBoundaryPanels,Length(FBoundaryPanels)-1);
  end;
  while Length(FBoundaryPanels)<Length(Boundaries) do begin
    I:=Length(FBoundaryPanels); SetLength(FBoundaryPanels,I+1);
    Panel:=TPreviewPanel.Create(Self); FBoundaryPanels[I]:=Panel; Panel.Parent:=FScroll;
    Panel.Name:='PageSubfileBoundary'+IntToStr(I); Panel.Caption:=''; Panel.BevelOuter:=bvNone;
    Panel.DoubleSeparator:=True; Panel.ParentBackground:=False; Panel.Cursor:=crHandPoint;
    Panel.OnMouseDown:=@BoundaryClick; Panel.Hint:='Click to show/hide; Ctrl+click to open the subfile'; Panel.ShowHint:=True;
  end;
  for I:=0 to High(FBoundaryPanels) do begin
    FBoundaryPanels[I].SeparatorCaption:=Boundaries[I].Caption; FBoundaryPanels[I].HelpKeyword:=Boundaries[I].Path;
    FBoundaryPanels[I].HelpContext:=Ord(Boundaries[I].Ending);
  end;
  if (FBlock>=0) and (FBlocks[FBlock].Editor<>nil) and FBlocks[FBlock].Editor.SourceFolded then begin
    FBlocks[FBlock].Editor.ReadOnly:=True;
    for I:=0 to High(FBlocks) do
      if not SourceCovered(FDocument.Blocks[I],ClipSourceRanges(Folded,BlockOffset(I),Length(FDocument.Blocks[I]))) then begin
        SetActive(I); Break;
      end;
  end;
  LayoutPages(nil);
end;
procedure TPagedEditor.BoundaryClick(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
begin if Assigned(FOnBoundaryClick) then FOnBoundaryClick(Sender,Button,Shift,X,Y); end;
procedure TPagedEditor.LayoutBoundaries(var Flow:TPageBlocks; var PageExtra:TPageShifts;
  const Slots:TPageSlots; const SheetTops,SlotTops:TPageShifts; out Projection:TColumnProjection);
var Gaps:TPageGaps; I,Index,Local,Y,J,Pitch:Integer;
  function SourceLine(const Block:TPageBlock):Integer;
  begin
    Result:=0;
    while (Result<High(Block.Lines)) and (Block.Lines[Result+1].SourceOffset<=Local) do Inc(Result);
  end;
  function Edge(const Block:TPageBlock; Line:Integer; Ending:Boolean):Integer;
  begin
    Result:=Block.Top; if Length(Block.Lines)=0 then Exit;
    Inc(Result,Block.Shifts[Line]);
    if Ending then Inc(Result,Block.Lines[Line].Bottom+Block.Lines[Line].EditorSpace)
    else Inc(Result,Block.Lines[Line].Top);
  end;
begin
  SetLength(Gaps,Length(FSourceBoundaries)); Pitch:=FDesign.Settings.Pitch;
  for I:=0 to High(Gaps) do begin
    LocateOffset(Max(0,FSourceBoundaries[I].Offset-Ord(FSourceBoundaries[I].Ending)),Index,Local);
    Index:=EnsureRange(Index,0,High(Flow)); FBoundaryPanels[I].Tag:=Index;
    J:=SourceLine(Flow[Index]);
    Gaps[I].Position:=Edge(Flow[Index],J,FSourceBoundaries[I].Ending);
    { Heading padding can overlap the previous line. Reserve the closing
      marker before the next line so its opening marker stays below it. }
    if FSourceBoundaries[I].Ending and (J=High(Flow[Index].Lines)) and (Index<High(Flow)) and
      (Flow[Index].FloatKind='') and (Flow[Index+1].FloatKind='') then begin
      Y:=Edge(Flow[Index+1],0,False);
      if Y>Edge(Flow[Index],J,False) then Gaps[I].Position:=Min(Gaps[I].Position,Y);
    end;
    with FBlocks[Index] do
      if Length(Base.Lines)=0 then Y:=PageBlockFirstPage(Base,Pitch)
      else Y:=PlacedLinePage(Base,SourceLine(Base),Pitch);
    Gaps[I].Height:=28; Gaps[I].Page:=EnsureRange(Y-1,0,High(PageExtra));
  end;
  InsertPageGaps(Flow,Gaps,PageExtra);
  ProjectColumns(Slots,SheetTops,SlotTops,PageExtra,Projection);
  for I:=0 to High(Gaps) do begin
    FBoundaryPanels[I].Color:=PaperColor;
    Index:=Gaps[I].Page; Y:=Gaps[I].Position;
    if Projection.ToSheet<>nil then Inc(Y,Projection.ToSheet[Index]);
    with FTextBounds[Flow[FBoundaryPanels[I].Tag].Kind] do
      FBoundaryPanels[I].SetDocumentBounds(Left+Ord(Slots[Index].Right)*(FTextBounds[pkBody].Width-Width),
        18+Top+Y,Width,Gaps[I].Height);
  end;
end;
function TPagedEditor.SizePaper:Integer;
var W,H,Ratio:Double; Portrait,Landscape:TRect; X,Y,CanvasWidth:Integer;
  function Sheet(Width,Height:Integer):TRect;
  var L:Integer;
  begin
    L:=Max(16,(CanvasWidth-Width) div 2); Result:=Rect(L,0,L+Width,Height);
  end;
begin
  with FDesign.Paper do begin
    W:=PaperWidth; H:=PaperHeight;
    if FSheetKinds=[pkLandscape] then begin W:=PaperHeight; H:=PaperWidth; end
    else if pkLandscape in FSheetKinds then begin W:=Max(W,H); H:=W; end;
    if FFitWidth or FFitPage then Result:=Max(160,PreviewLayoutWidth(FScroll)-48)
    else Result:=Max(160,Round(W*96/72.27*FZoomPercent/100));
    if FFitPage then Result:=Max(80,Min(Result,Floor(Max(80,FScroll.ClientHeight-36)*W/H)));
    Ratio:=Result/W; FScale:=Ratio*72.27/120; CanvasWidth:=Max(FScroll.ClientWidth,Result+32);
    Portrait:=Sheet(Round(PaperWidth*Ratio),Round(PaperHeight*Ratio));
    Landscape:=Sheet(Portrait.Height,Portrait.Width);
    FSheetBounds[False]:=Portrait; FSheetBounds[True]:=Landscape;
    FTextBounds[pkSheet]:=Rect(Portrait.Left-10,0,Portrait.Right+10,Portrait.Height);
    X:=Portrait.Left+Round(Left*Ratio)-10; Y:=Round(Top*Ratio);
    FTextBounds[pkBody]:=Rect(X,Y,X+Max(80,Round(BodyWidth*Ratio)+20),Y+Max(40,Round(Height*Ratio)));
    FTextBounds[pkWide]:=FTextBounds[pkBody];
    FColumnRule:=0; if ColumnRule>0 then FColumnRule:=Max(1,Round(ColumnRule*Ratio));
    FTextBounds[pkColumn]:=Rect(X,Y,X+Max(80,Round(ColumnWidth*Ratio)+20),FTextBounds[pkBody].Bottom);
    { The lower margin becomes the left margin after the quarter turn. }
    X:=Landscape.Left+Round((PaperHeight-Top-Height)*Ratio)-10; Y:=Round(Left*Ratio);
    FTextBounds[pkLandscape]:=Rect(X,Y,X+Max(80,Round(Height*Ratio)+20),Y+Max(40,Round(BodyWidth*Ratio)));
  end;
end;
procedure TPagedEditor.LayoutPages(Sender:TObject);
var I,J,PageWidth,Anchor,AnchorTop,ScrollY,ScrollX,OldWidth,Count,Extra:Integer;
    Pages,SourcePages:TSourcePages; Flow:TPageBlocks; Expanded:TExpandedPageLines; PageExtra:TPageShifts; Revision:QWord; Reflow:Boolean;
    Entry:TContentsEntry; Chapters:Boolean;
    AnchorFraction,OldScale:Double;
    Rotated:array of Boolean; SheetTops,SlotTops:TPageShifts; Paper,BodyBounds:TRect;
    Slots:TPageSlots; Projection:TColumnProjection;
    ZoomChanged,AtEnd:Boolean;
    Deadline:QWord; LineHeight,Columns,Pass:Integer;
    TopSkip:TPageTopSkipLookup;
begin
  { Removing child controls can resize the viewport while the old paragraphs
    are being replaced. Only the explicit layout has the new document. }
  if FPlacing or FUpdatingViewport or (Length(FBlocks)=0) or (FLoading and (Sender<>nil)) then Exit;
  FPlacing:=True;
  ScrollY:=FScroll.VertScrollBar.Position; ScrollX:=FScroll.HorzScrollBar.Position; Anchor:=-1; AnchorFraction:=0;
  AtEnd:=(ScrollY>0) and (ScrollY+FScroll.ClientHeight>=FScroll.VertScrollBar.Range-1);
  { Keep the requested scroll position when a source control appears or
    disappears. During document reflow, anchor by geometry to account for floats. }
  if not (Sender is TPageText) then
    for I:=0 to High(FBlocks) do if FBlocks[I].Flow.Top<=ScrollY then
      if (Anchor<0) or (FBlocks[I].Flow.Top>FBlocks[Anchor].Flow.Top) then Anchor:=I;
  if Anchor>=0 then AnchorFraction:=(ScrollY-FBlocks[Anchor].Flow.Top)/Max(1,FBlocks[Anchor].Flow.Height);
  AnchorTop:=0; if Anchor>=0 then AnchorTop:=FBlocks[Anchor].Flow.Top;
  Reflow:=False;
  try
    OldScale:=FScale; OldWidth:=FTextBounds[pkBody].Width; PageWidth:=SizePaper;
    ZoomChanged:=(OldWidth<>FTextBounds[pkBody].Width) or (OldScale<>FScale);
    SetLength(Flow,Length(FBlocks)); SetLength(Expanded,Length(FBlocks)); SetLength(Pages,Length(FBlocks));
    { Paginate long documents in two stages. Visible paragraphs always use
      measured lines. The rest share the idle budget with page references. }
    FNextMeasure:=-1; Deadline:=0;
    if (Length(FBlocks)>=512) and not FFurnitureRegistry.Presentation and (Length(FFoldedSources)=0) then begin
      Deadline:=GetTickCount64+180;
      LineHeight:=Max(1,Round(1.2*PagePixelsPerPoint*DocumentFontPoints(FHeader)));
      Columns:=Max(1,Round(FDesign.Width[pkBody]*2.6/LineHeight));
    end;
    for I:=0 to High(FBlocks) do begin
      with FBlocks[I] do begin
        Pages[I].Offset:=BlockOffset(I)+FContextDelta;
        if not Measured then begin
          if (Deadline>0) and (Kind in [pkBody,pkColumn]) and (I<>FBlock) and not EditorNeeded(I) and
             (Estimated or (GetTickCount64>=Deadline) or ((I>0) and IsGeneratedTeXBlock(ContextSource))) then begin
            { Reuse old geometry while a changed document is being measured.
              New paragraphs need only an extent for the temporary scroll range. }
            if Base.NativeHeight=0 then
              Base.NativeHeight:=LineHeight*Min(Max(1,FDesign.Settings.Body div LineHeight),1+Length(ContextSource) div Columns);
            if FNextMeasure<0 then FNextMeasure:=I;
          end else MeasureBlock(I);
        end else if ZoomChanged and EditorNeeded(I) then Configure(Editor,I);
        Estimated:=not Measured;
      end;
      Flow[I]:=FBlocks[I].Base;
    end;
    TopSkip:=nil; if FContext.TopSkipEventCount>0 then TopSkip:=@FContext.PageTopSkipAt;
    for Pass:=1 to 4 do begin
      Count:=LayoutDocumentPages(Flow,FDesign.Settings,Pages,TopSkip,Slots,SourcePages);
      I:=NextColumnFit(Flow); if (I<0) or (Pass=4) then Break;
      while I>=0 do begin
        if FBlocks[I].Measured then begin
          FBlocks[I].Base.Columns:=Flow[I].Columns; MeasureBlock(I); Flow[I]:=FBlocks[I].Base;
        end;
        I:=NextColumnFit(Flow,I+1);
      end;
    end;
    SetLength(Rotated,Count); SetLength(SheetTops,Count+1);
    for I:=0 to High(FBlocks) do begin
      FBlocks[I].Base:=Flow[I];
      if (Flow[I].Kind=pkLandscape) and (Flow[I].Height>0) then
        for J:=Pages[I].Page-1 to Slots[Min(Length(Slots),PageBlockLastPage(Flow[I],FDesign.Settings.Pitch))-1].Sheet do Rotated[J]:=True;
    end;
    for I:=0 to Count-1 do SheetTops[I+1]:=SheetTops[I]+FSheetBounds[Rotated[I]].Height+24;
    SlotTops:=SheetTops;
    if Length(Slots)>Count then begin
      SlotTops:=nil; SetLength(SlotTops,Length(Slots)+1);
      for I:=0 to High(Slots) do SlotTops[I+1]:=SlotTops[I]+FSheetBounds[Rotated[Slots[I].Sheet]].Height+24;
    end;
    for I:=0 to High(Flow) do begin
      ProjectPageBlock(Flow[I],FDesign.Settings.Pitch,SlotTops,FScale/PageDesignScale);
      if not FBlocks[I].Folded and (FBlocks[I].Editor<>nil) and
        (FBlocks[I].Editor.PageSourcesExpanded or FBlocks[I].Editor.PageHovering or (I=FBlock)) then
        Expanded[I]:=FBlocks[I].Editor.PageEditingLines
      else Expanded[I]:=Flow[I].Lines;
    end;
    ExpandPageSources(Flow,Expanded,SlotTops,PageExtra);
    LayoutBoundaries(Flow,PageExtra,Slots,SheetTops,SlotTops,Projection);
    for I:=0 to High(FBlocks) do begin
      BodyBounds:=FTextBounds[Flow[I].Kind];
      if Projection.Starts=nil then FBlocks[I].Parts:=nil
      else ProjectParagraph(Flow[I],PageBlockFirstPage(FBlocks[I].Base,FDesign.Settings.Pitch)-1,
        PageBlockLastPage(FBlocks[I].Base,FDesign.Settings.Pitch)-1,Slots,Projection,FBlocks[I].Parts);
      FBlocks[I].Flow:=Flow[I]; Inc(FBlocks[I].Flow.Top,18+BodyBounds.Top);
      with FBlocks[I] do begin
        ViewTop:=FBlocks[I].Flow.Top; ViewBottom:=ViewTop+FBlocks[I].Flow.Height;
        if Length(Parts)>0 then begin
          ViewBottom:=ViewTop;
          for J:=0 to High(Parts) do begin
            Inc(Parts[J].Top,18+BodyBounds.Top);
            ViewTop:=Min(ViewTop,Parts[J].Top); ViewBottom:=Max(ViewBottom,Parts[J].Top+Parts[J].Height);
          end;
        end;
      end;
      if FBlocks[I].Editor<>nil then begin
        FBlocks[I].Editor.ConfigurePageLayout(Flow[I].Shifts,Max(0,Flow[I].Height));
        if EditorNeeded(I) then FitEditor(I);
      end;
    end;
    Revision:=FContext.PageRevision; FContext.SetNativePages(SourcePages,Count);
    if Revision<>FContext.PageRevision then FPendingMap:=True;
    { Resolve references against the complete map. Bound successive passes
      when a changed page number moves the line that determines it. }
    if FPendingMap and not Paginating and (FPagePass<3) then begin
      FPendingMap:=False; Inc(FPagePass);
      for I:=0 to High(FBlocks) do with FBlocks[I] do
        if IsGeneratedTeXBlock(ContextSource) or HasPageReferences(ContextSource) or
          (Pos('\marginpar',ContextSource)>0) then begin
          Measured:=False;
          if Editor<>nil then Editor.InvalidateContext;
          if (Deadline<>0) and not EditorNeeded(I) then begin
            Estimated:=True;
            if FNextMeasure<0 then FNextMeasure:=I;
          end else Reflow:=True;
        end;
    end;
    for I:=Count to High(FPages) do FPages[I].Free;
    SetLength(FPages,Count);
    FPageStyles:=nil; SetLength(FPageStyles,Count);
    if FColumnRule>0 then for I:=0 to High(Slots) do if Slots[I].TwoColumns then begin
      J:=Slots[I].Sheet;
      FPageStyles[J].RuleWidth:=FColumnRule;
      FPageStyles[J].RuleInset:=Round(Slots[I].Inset*FScale/PageDesignScale);
    end;
    for I:=0 to High(FBlocks) do begin
      J:=EnsureRange(Pages[I].Page-1,0,Count-1);
      with FPageStyles[J] do begin
        Setup:=Setup+FBlocks[I].PageStyle; Here:=Here+FBlocks[I].ThisPageStyle;
        if Pos('\maketitle',FDocument.Blocks[I])>0 then Here:=Here+'\thispagestyle{plain}';
      end;
      if FBlocks[I].Base.Kind=pkSheet then
        for Extra:=J to Min(Count-1,J+Length(FBlocks[I].Base.Lines)-1) do FPageStyles[Extra].Here:='\thispagestyle{empty}';
    end;
    { Running heads use the optional short title and the actual heading
      number. A manual contents entry does not change either mark. }
    Chapters:=FContext.Styles.HasChapters;
    for Entry in FContext.Contents do if not Entry.Manual and (Entry.Extension='toc') and
      ((Entry.Kind='chapter') or (Entry.Kind='section') or ((Entry.Kind='subsection') and not Chapters)) then begin
      J:=EnsureRange(FContext.PhysicalPage(Entry.Offset)-1,0,Count-1);
      with FPageStyles[J] do begin
        AddPageHeading(Marks,FContext.Styles,FContext.SectionStateBefore(Entry.Offset+1),Entry.Kind,Entry.Number,Entry.Title);
        if Entry.Kind='chapter' then Here:=Here+'\thispagestyle{plain}';
      end;
    end;
    Extra:=0;
    for I:=0 to High(FPages) do begin
      if I>0 then ContinuePageMarks(FPageStyles[I].Marks,FPageStyles[I-1].Marks);
      FPageStyles[I].Rotated:=Rotated[I]; FPageStyles[I].Extra:=PageExtra[I];
      Paper:=FSheetBounds[Rotated[I]];
      OffsetRect(Paper,0,18+SheetTops[I]+Extra-Paper.Top); Inc(Paper.Bottom,PageExtra[I]);
      FPageStyles[I].Bounds:=Paper;
      if FPages[I]<>nil then FPages[I].SetDocumentBounds(Paper.Left,Paper.Top,Paper.Width,Paper.Height);
      Inc(Extra,PageExtra[I]);
    end;
    FScroll.Color:=UIBackground; FScroll.VertScrollBar.Range:=18+SheetTops[Count]+Extra; FScroll.HorzScrollBar.Range:=Max(FScroll.ClientWidth,PageWidth+48);
    FScroll.VertScrollBar.Page:=Max(1,FScroll.ClientHeight); FScroll.HorzScrollBar.Page:=Max(1,FScroll.ClientWidth);
    if AtEnd and not ZoomChanged then ScrollY:=Max(0,FScroll.VertScrollBar.Range-FScroll.ClientHeight)
    else if (Anchor>=0) and (OldWidth<>0) then begin
      if ZoomChanged then ScrollY:=FBlocks[Anchor].Flow.Top+Round(AnchorFraction*FBlocks[Anchor].Flow.Height)
      else Inc(ScrollY,FBlocks[Anchor].Flow.Top-AnchorTop);
    end;
  finally SetPreviewScroll(FScroll,ScrollX,ScrollY); FPlacing:=False; FViewportDirty:=True; end;
  if Reflow then LayoutPages(nil);
  UpdateVisible;
end;
procedure TPagedEditor.ViewportChanged(Sender:TObject);
begin
  if FLoading or FPlacing or FUpdatingViewport or FViewportQueued then Exit;
  FViewportQueued:=True; Application.QueueAsyncCall(@RefreshViewport,0);
end;
procedure TPagedEditor.RefreshViewport(Data:PtrInt);
begin
  FViewportQueued:=False;
  if not FLoading then UpdateVisible;
end;
function TPagedEditor.PagePanel(Number:Integer):TNativePage;
var Paper:TRect;
begin
  if (Number<1) or (Number>Length(FPages)) then Exit(nil);
  Result:=FPages[Number-1];
  if Result<>nil then Exit;
  Paper:=FPageStyles[Number-1].Bounds;
  Result:=TNativePage.Create(Self); FPages[Number-1]:=Result;
  Result.Name:='NativePage'+IntToStr(Number);
  Result.Visible:=False; Result.Tag:=Number-1; Result.BevelOuter:=bvNone;
  Result.SetDocumentBounds(Paper.Left,Paper.Top,Paper.Width,Paper.Height);
end;
procedure TPagedEditor.ConfigurePaper(Index:Integer);
var I,Number:Integer; Options,Numbering:string; Body:TRect;
begin
  { Font and fancyhdr parsing is needed only for visible paper. Keep
    one copy of each change to the running style in the document. }
  Options:=FHeader;
  for I:=0 to Index do if FPageStyles[I].Setup<>'' then Options:=Options+FPageStyles[I].Setup;
  Body:=FTextBounds[pkBody]; Number:=FContext.PageCounter(Index+1,Numbering);
  PagePanel(Index+1).Color:=PaperColor;
  FPages[Index].FRuleWidth:=FPageStyles[Index].RuleWidth; FPages[Index].FRuleInset:=FPageStyles[Index].RuleInset;
  with FPageStyles[Index] do
    FPages[Index].Configure(FHeader,FDirectory,FEngine,FFurnitureRegistry,
      PageFurniture(Options+Here,Number,Marks,Numbering),FScale,
      Body.Left-FSheetBounds[False].Left+10,Body.Top,Body.Width-20,Body.Height+Ord(not Rotated)*Extra,Rotated);
end;
procedure TPagedEditor.UpdateVisible;
var I,ViewTop,ViewBottom,Padding:Integer; InView,WasVisible,Restack:Boolean; View:TRect; Pane:TPreviewPanel;
begin
  if FPlacing or FUpdatingViewport or FResolving then Exit;
  if Paginating and (FViewportDirty or (FScroll.VertScrollBar.Position<>FViewport.Top)) then ResolveViewport;
  View:=Rect(FScroll.HorzScrollBar.Position,FScroll.VertScrollBar.Position,
    FScroll.HorzScrollBar.Position+FScroll.ClientWidth,FScroll.VertScrollBar.Position+FScroll.ClientHeight);
  if not FViewportDirty and (View=FViewport) then Exit;
  Restack:=FViewportDirty;
  FUpdatingViewport:=True; FScroll.DisableAlign;
  try
  { Prepare a few lines ahead. Keep nearby controls a little longer when
    scrolling back across a boundary. }
  Padding:=EnsureRange(FScroll.ClientHeight div 6,80,240);
  ViewTop:=View.Top-Padding; ViewBottom:=View.Bottom+Padding;
  for I:=0 to High(FPages) do begin
    InView:=(FPageStyles[I].Bounds.Bottom>=ViewTop) and (FPageStyles[I].Bounds.Top<=ViewBottom);
    if InView then begin
      if FViewportDirty or (FPages[I]=nil) or not FPages[I].Visible then ConfigurePaper(I);
      if FPages[I].Parent=nil then FPages[I].Parent:=FScroll;
      FPages[I].SyncScrollPosition;
      if not FPages[I].Visible then begin FPages[I].Visible:=True; FPages[I].SendToBack; Restack:=True; end;
    end else if (FPages[I]<>nil) and FPages[I].Visible then begin
      FPages[I].Visible:=False; QueueEviction;
    end;
  end;
  for I:=0 to High(FBoundaryPanels) do begin
    FBoundaryPanels[I].SyncScrollPosition;
    InView:=(FBoundaryPanels[I].DocumentOrigin.Y+FBoundaryPanels[I].Height>=ViewTop) and
      (FBoundaryPanels[I].DocumentOrigin.Y<=ViewBottom);
    if InView and not FBoundaryPanels[I].Visible then Restack:=True;
    FBoundaryPanels[I].Visible:=InView;
  end;
  for I:=0 to High(FBlocks) do begin
    WasVisible:=(FBlocks[I].Panel<>nil) and FBlocks[I].Panel.Visible;
    InView:=(FBlocks[I].ViewBottom>=ViewTop-Ord(WasVisible)*Padding) and
      (FBlocks[I].ViewTop<=ViewBottom+Ord(WasVisible)*Padding) and not FBlocks[I].Folded;
    if InView then begin
      if not WasVisible or FViewportDirty then ParagraphEditor(I);
      FBlocks[I].Panel.SyncScrollPosition;
      if Length(FBlocks[I].Parts)>1 then FitContinuations(I);
      if not WasVisible then begin
        FBlocks[I].Panel.Visible:=True; FBlocks[I].Editor.Invalidate; Restack:=True;
      end;
    end else if FBlocks[I].Editor<>nil then begin
      FBlocks[I].Panel.Visible:=(I=FBlock) and not FBlocks[I].Folded;
      FBlocks[I].Editor.HideContinuations;
      if I=FBlock then begin FBlocks[I].Panel.SyncScrollPosition; Continue; end;
      FBlocks[I].Editor.ReleaseRenderCache;
      if not EditorNeeded(I) then QueueEviction;
    end;
  end;
  FViewport:=View; FViewportDirty:=False;
  finally FScroll.EnableAlign; FUpdatingViewport:=False; end;
  if not Restack then Exit;
  { Restore native stacking after the newly visible widgets are allocated.
    Long text controls also span the space reserved for floats. }
  for I:=0 to High(FBlocks) do if (FBlocks[I].Panel<>nil) and FBlocks[I].Panel.Visible then begin
    FBlocks[I].Panel.BringToFront;
    for Pane in FBlocks[I].Editor.FContinuations do if Pane.Visible then Pane.BringToFront;
  end;
  for I:=0 to High(FBlocks) do if (FBlocks[I].Flow.FloatKind<>'') and (FBlocks[I].Panel<>nil) and FBlocks[I].Panel.Visible then
    FBlocks[I].Panel.BringToFront;
  for I:=0 to High(FBoundaryPanels) do if FBoundaryPanels[I].Visible then
    FBoundaryPanels[I].BringToFront;
  {$IFDEF LCLgtk3}
  { GTK can reset sibling allocations while restoring the page order. }
  for I:=0 to High(FPages) do if (FPages[I]<>nil) and FPages[I].Visible then FPages[I].SyncScrollPosition;
  {$ENDIF}
end;
procedure TPagedEditor.QueueEviction;
begin
  if FEvictionQueued then Exit;
  FEvictionQueued:=True; Application.QueueAsyncCall(@EvictEditors,0);
end;
procedure TPagedEditor.EvictEditors(Data:PtrInt);
var I:Integer; Editor:TPageText;
begin
  FEvictionQueued:=False;
  if FLoading or FPlacing or FUpdatingViewport or FHandlingInput or FSelecting then begin
    FViewportDirty:=True; Exit;
  end;
  { Release native controls after callbacks finish. }
  FScroll.DisableAlign;
  try
    for I:=0 to High(FPages) do if (FPages[I]<>nil) and not FPages[I].Visible then FreeAndNil(FPages[I]);
    for I:=0 to High(FBlocks) do begin
      Editor:=FBlocks[I].Editor;
      if (Editor=nil) or EditorNeeded(I) or Editor.MouseSelecting then Continue;
      FBlocks[I].Editor:=nil; DetachPageEditor(Editor);
      FreeAndNil(FBlocks[I].Panel);
    end;
  finally FScroll.EnableAlign; end;
end;
procedure TPagedEditor.EditorBackground(Sender:TObject);
var Editor:TMathEditor; I,Y,Index,First,Last:Integer; Paper:TRect;
begin
  Editor:=TMathEditor(Sender); Index:=EditorIndex(Sender);
  if (Index>=0) and (FBlocks[Index].Flow.Kind=pkColumn) then begin
    Editor.Canvas.Brush.Color:=PaperColor; Editor.Canvas.FillRect(Editor.Canvas.ClipRect); Exit;
  end;
  Editor.Canvas.Brush.Color:=UIBackground; Editor.Canvas.FillRect(Editor.ClientRect);
  if Index<0 then Exit;
  First:=Max(FBlocks[Index].Flow.Top,FScroll.VertScrollBar.Position);
  Last:=Min(FBlocks[Index].Flow.Top+Editor.Height,FScroll.VertScrollBar.Position+FScroll.ClientHeight);
  for I:=0 to High(FPages) do begin
    if FPages[I]=nil then Continue;
    Y:=FPages[I].DocumentOrigin.Y+FPages[I].Height;
    if (Y+24<First) or (FPages[I].DocumentOrigin.Y>Last) then Continue;
    Paper:=Rect(0,0,FPages[I].Width,FPages[I].Height);
    OffsetRect(Paper,FPages[I].DocumentOrigin.X-FBlocks[Index].Panel.DocumentOrigin.X,
      FPages[I].DocumentOrigin.Y-FBlocks[Index].Panel.DocumentOrigin.Y);
    Editor.Canvas.Brush.Color:=PaperColor; Editor.Canvas.FillRect(Paper);
    Dec(Y,FBlocks[Index].Flow.Top);
    Editor.Canvas.Brush.Color:=UIBackground;
    Editor.Canvas.FillRect(Rect(0,Y,Editor.Width,Y+24));
    FPages[I].PaintFurniture(Editor.Canvas,FPages[I].DocumentOrigin-FBlocks[Index].Panel.DocumentOrigin);
  end;
end;
procedure TPagedEditor.CopyChangesTo(Document:TTeXDocument);
begin
  if (FChangedBlock>=0) and (Document.Blocks.Count=BlockCount) then
    Document.Blocks[FChangedBlock]:=FDocument.Blocks[FChangedBlock]
  else Document.Assign(FDocument);
end;
procedure TPagedEditor.RememberEdit(Typing:Boolean);
var NowTick:QWord; Caret:Integer;
begin
  NowTick:=GetTickCount64;
  if Typing then Caret:=VisualEditor.EditCaretBefore else Caret:=VisualEditor.SourceCaret;
  if not Typing or (FLastUndo=0) or (FUndoBlock<>FBlock) or (FUndoCaret<>Caret) or (NowTick-FLastUndo>700) then
    FHistory.Remember(FDocument,FBlock,Caret);
  FUndoBlock:=FBlock; FUndoCaret:=VisualEditor.SourceCaret;
  if Typing then FLastUndo:=NowTick else FLastUndo:=0;
end;
function TPagedEditor.ReusePageLines(Index:Integer):Boolean;
var Old:TPageBlock; Lines:TPageLines; Line:TPageLine; I:Integer;
begin
  Result:=False;
  with FBlocks[Index] do begin
    if not Measured then Exit;
    Measured:=False;
    if Estimated or Folded or not (Kind in [pkBody,pkColumn]) or Editor.PageSourcesExpanded or Editor.DefinitionSourceEditing or
       (Length(FSourceBoundaries)>0) or (FContext.TopSkipEventCount<>0) then Exit;
    Old:=Base;
    FPlacing:=True;
    try
      MeasureBlock(Index);
      if (Old.NativeHeight<>Base.NativeHeight) or (Length(Old.Lines)<>Length(Base.Lines)) or
        (Length(Old.Spaces)<>Length(Base.Spaces)) or (Old.FloatKind<>Base.FloatKind) or
        (Old.Placement<>Base.Placement) or not CompareMem(@Old.TextEdges,@Base.TextEdges,SizeOf(TPageTextEdges)) or
        not CompareMem(@Old.TrailingSpace,@Base.TrailingSpace,SizeOf(TPageSpace)) then Exit;
      { Only the byte offsets may change. Page references refresh after the
        edit burst, while the caret uses the new source map immediately. }
      if (Length(Base.Spaces)>0) and not CompareMem(Pointer(Old.Spaces),Pointer(Base.Spaces),Length(Base.Spaces)*SizeOf(TPageLineSpace)) then Exit;
      Lines:=Editor.PageEditingLines;
      if (Length(Lines)<>Length(Base.Lines)) or (Length(Lines)<>Length(Flow.Lines)) then Exit;
      for I:=0 to High(Lines) do begin
        Line:=Old.Lines[I]; Line.SourceOffset:=Base.Lines[I].SourceOffset;
        if not CompareMem(@Line,@Base.Lines[I],SizeOf(Line)) or
          (Lines[I].EditorSpace<>Flow.Lines[I].EditorSpace) then Exit;
      end;
      Flow.Lines:=Lines; FitEditor(Index); Result:=True;
    finally FPlacing:=False; end;
  end;
end;
procedure TPagedEditor.EditorChanged(Sender:TObject);
var Index,I,Anchor,Caret:Integer; Editor:TMathEditor;
begin
  if FLoading then Exit; Index:=EditorIndex(Sender); if Index<0 then Exit; FBlock:=Index;
  if FDocument.Blocks[Index]=VisualEditor.Formula then Exit;
  if not VisualEditor.FormattingSource then RememberEdit(True);
  VisualEditor.GetSourceSelection(Anchor,Caret);
  if FDocument.EditParagraph(Index,VisualEditor.Formula,Anchor,Caret) then begin
    FChangedBlock:=-1; FLoading:=True;
    try
      for I:=0 to High(FBlocks) do begin
        Editor:=FBlocks[I].Editor;
        if (Editor=nil) or (Editor.Formula=FDocument.Blocks[I]) then Continue;
        FBlocks[I].Measured:=False;
        if I=Index then begin
          Editor.ReplaceSource(FDocument.Blocks[I],Caret); Editor.SetSourceSelection(Anchor,Caret);
        end else Editor.LoadParagraph(FDocument.Blocks[I],nil);
      end;
    finally FLoading:=False; end;
  end else FChangedBlock:=Index;
  FContextDue:=GetTickCount64+150;
  if FChangedBlock<0 then FBlocks[Index].Measured:=False;
  if not ReusePageLines(Index) then LayoutPages(nil);
  SelectionChanged(VisualEditor);
  if Assigned(FOnChange) then FOnChange(Self);
end;
procedure TPagedEditor.EditorLayout(Sender:TObject);
var Index:Integer;
begin
  if FLoading or FPlacing or FUpdatingViewport then Exit;
  Index:=EditorIndex(Sender); if Index<0 then Exit;
  if TMathEditor(Sender).Formula<>FDocument.Blocks[Index] then Exit;
  if not TMathEditor(Sender).PageSourcesExpanded and
    (Round(FBlocks[Index].Base.NativeHeight*(FScale/PageDesignScale))<>TMathEditor(Sender).NativeHeight) then
    FBlocks[Index].Measured:=False;
  LayoutPages(Sender);
end;
procedure TPagedEditor.Poll(Sender:TObject);
var Value:string; Offset:Integer;
begin
  if FLoading or FPlacing or FUpdatingViewport then Exit;
  if (FReblockDue<>0) and (GetTickCount64>=FReblockDue) then begin
    FReblockDue:=0; FContextDue:=0; Value:=Source; Offset:=FReblockOffset; FDocument.ParseFile(Value); ResetBlocks(Offset);
    if Assigned(FOnChange) then FOnChange(Self);
    if VisualEditor.CanFocus then VisualEditor.SetFocus;
  end;
  if (FContextDue<>0) and (GetTickCount64>=FContextDue) then begin FContextDue:=0; UpdateContext; LayoutPages(nil); end;
  UpdateVisible;
end;
procedure TPagedEditor.SelectionChanged(Sender:TObject);
var P:TPoint; Y,Caret,A,B:Integer; Moved:Boolean; Key:string;
begin
  if FLoading or FPlacing or FUpdatingViewport or FApplyingSelection or FSelecting or (FBlock<0) or (Sender<>VisualEditor) then Exit;
  { A Shift movement notifies the new caret before DocumentGesture sets
    the selection. Keep the original document anchor until then. }
  if not VisualEditor.SelectionGesture then begin
    VisualEditor.GetSourceSelection(A,B);
    FSelectionAnchor:=BlockOffset(FBlock)+A; FSelectionFocus:=BlockOffset(FBlock)+B;
  end;
  Caret:=VisualEditor.SourceCaret; Moved:=(FLastCaretBlock<>FBlock) or (FLastCaret<>Caret);
  FLastCaretBlock:=FBlock; FLastCaret:=Caret;
  Key:=VisualEditor.PageCaptionKey; if Key<>'' then Key:=IntToStr(FBlock)+Key;
  if Key<>FCaptionKey then begin FCaptionKey:=Key; LayoutPages(nil); end;
  { Layout/cache refreshes also notify selection. Only a caret move follows it. }
  if Moved and not VisualEditor.SelectionGesture and VisualEditor.Focused then begin
    P:=CaretPosition(FBlock); Y:=P.Y;
    if Y<FScroll.VertScrollBar.Position+12 then SetPreviewScroll(FScroll,FScroll.HorzScrollBar.Position,Max(0,Y-24))
    else if Y>FScroll.VertScrollBar.Position+FScroll.ClientHeight-18 then SetPreviewScroll(FScroll,FScroll.HorzScrollBar.Position,Y-FScroll.ClientHeight+36);
  end;
  if Assigned(FOnSelectionChange) then FOnSelectionChange(Self);
end;
procedure TPagedEditor.GeneratedAction(Sender:TObject; const Command:string; Target:Integer; Configure:Boolean);
begin
  if not Configure and (Target>=Length(FDocument.Preamble)+FContextDelta) and (Target<=BodyEnd+FContextDelta) then
    RevealOffset(Target-FContextDelta)
  else if Assigned(FOnGeneratedAction) then FOnGeneratedAction(Sender,Command,Target,Configure);
end;
function TPagedEditor.SourceOffset:Integer;
begin Result:=0; if FSelectionFocus>=0 then Result:=FSelectionFocus else if FBlock>=0 then Result:=BlockOffset(FBlock)+VisualEditor.SourceCaret; end;
{$I pagedselection.inc}
procedure TPagedEditor.ParagraphBreak(Sender:TObject);
begin
  VisualEditor.InsertBody(LineEnding+LineEnding,Length(LineEnding)*2);
  FReblockOffset:=SourceOffset; FReblockDue:=GetTickCount64+1;
end;
procedure TPagedEditor.Boundary(Sender:TObject; Direction:Integer; Merge:Boolean);
var Index,Offset,Anchor,Focus:Integer;
begin
  Index:=FBlock+Direction; if (Index<0) or (Index>=Length(FBlocks)) then Exit;
  if not Merge then begin
    if Direction<0 then Offset:=Length(TrimRight(FDocument.Blocks[Index])) else Offset:=0;
    if VisualEditor.SelectionGesture then begin
      GetSourceSelection(Anchor,Focus);
      SetSourceSelection(Anchor,BlockOffset(Index)+Offset);
      if VisualEditor.CanFocus then VisualEditor.SetFocus;
    end else ActivateBlock(Index,Offset);
    Exit;
  end;
  if Direction<0 then begin Index:=FBlock-1; Offset:=Length(TrimRight(FDocument.Blocks[Index])); end
  else begin Index:=FBlock; Offset:=Length(TrimRight(FDocument.Blocks[Index])); end;
  RememberEdit;
  FDocument.Blocks[Index]:=TrimRight(FDocument.Blocks[Index])+' '+TrimLeft(FDocument.Blocks[Index+1]); FDocument.Blocks.Delete(Index+1);
  FReblockOffset:=BlockOffset(Index)+Offset; FReblockDue:=GetTickCount64+1;
end;
procedure TPagedEditor.RestoreHistory(Undoing:Boolean; Steps:Integer);
var Index,Caret,Offset:Integer; HandlingInput:Boolean;
begin
  if FReadOnly then Exit;
  Index:=FBlock; Caret:=VisualEditor.SourceCaret;
  if not FHistory.Restore(FDocument,Undoing,Steps,Index,Caret) then Exit;
  FContextDue:=0; FReblockDue:=0;
  Offset:=FDocument.SourceOffset(Index,Caret);
  HandlingInput:=FHandlingInput; FHandlingInput:=True;
  try
    ResetBlocks(Offset);
    if Assigned(FOnChange) then FOnChange(Self);
  finally FHandlingInput:=HandlingInput; end;
end;
procedure TPagedEditor.History(Sender:TObject);
begin Undo; end;
procedure TPagedEditor.Redo(Sender:TObject);
begin RedoEdit; end;
procedure TPagedEditor.SetZoom(Percent:Integer; FitWidth:Boolean; FitPage:Boolean);
begin FZoomPercent:=EnsureRange(Percent,10,800); FFitWidth:=FitWidth; FFitPage:=FitPage; LayoutPages(nil); end;
function TPagedEditor.ScalePercent:Integer;
begin Result:=Max(1,Round(FScale*125)); end;
function TPagedEditor.CurrentPage:Integer;
var First,Last,I,Y,Caret,TopY:Integer;
begin
  TopY:=FScroll.VertScrollBar.Position; Y:=TopY+FScroll.ClientHeight div 3;
  if (FBlock>=0) and (FBlock<Length(FBlocks)) and (FBlocks[FBlock].Editor<>nil) then begin
    Caret:=CaretPosition(FBlock).Y;
    if (Caret>=TopY) and (Caret<TopY+FScroll.ClientHeight) then Y:=Caret;
  end;
  First:=0; Last:=Length(FPages);
  while First<Last do begin
    I:=First+(Last-First) div 2;
    if Y>=FPageStyles[I].Bounds.Top then First:=I+1 else Last:=I;
  end;
  Result:=Max(1,First);
end;
procedure TPagedEditor.Undo;
begin RestoreHistory(True,1); end;
procedure TPagedEditor.RedoEdit;
begin RestoreHistory(False,1); end;
procedure TPagedEditor.Recompile(const Engine:string);
var I:Integer;
begin
  VisualEditor.FinishCommand; if Engine<>'' then FEngine:=Engine;
  FContext.Invalidate;
  for I:=0 to High(FBlocks) do begin
    FBlocks[I].Measured:=False;
    if FBlocks[I].Editor<>nil then FBlocks[I].Editor.InvalidateContext;
  end;
  UpdateContext;
  LayoutPages(nil);
end;
end.
