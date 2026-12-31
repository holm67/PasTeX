unit MathEditor;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, SysUtils, Contnrs, Types, Math, Dialogs, Forms, Controls, Graphics, ExtCtrls, StdCtrls, Menus,
  LCLType, LMessages, LazUTF8, MathModel, TeXMacros, CommandDefinition, TeXDocumentMetrics, TeXBibliography, ParagraphModel, ProseEditing, PreviewImage, GeneratedPreview, VectorPreview, DraftLayout, MathSelection, TeXContext, UITheme, TeXTables, SourceRanges, TeXProject, TeXTextStyle, TeXStyles, TextSelectionStyle, NativePagination
  , NativeFloats, TeXDocument{$IFDEF LCLqt5}, Qt5{$ENDIF}{$IFDEF LCLqt6}, Qt6{$ENDIF};
type
  TDocumentGestureEvent = procedure(Sender:TObject; Position:TPoint; Phase:Integer; Shift:TShiftState) of object;
  TDocumentKeyEvent = procedure(Sender:TObject; Key:Word; Shift:TShiftState; var Handled:Boolean) of object;
  TDocumentTextEvent = procedure(Sender:TObject; const Value:string; var Handled:Boolean) of object;
  TSourceLinkEvent = procedure(Sender:TObject; Offset:Integer; var Handled:Boolean) of object;
  TGeneratedActionEvent=procedure(Sender:TObject; const Command:string; Target:Integer; Configure:Boolean) of object;
  TParagraphBoundaryEvent = procedure(Sender:TObject; Direction:Integer; Merge:Boolean) of object;
  TMathRegion = TDraftRegion;
  TPageCaption=record Text:string; Bounds:TRect; Line,Space:Integer; end;
  TPageCaptions=array of TPageCaption;
  TEditorTextStyle=class
    Style:TTeXTextStyle;
    Color:TColor;
  end;
  TInsertionTarget=(itEquation,itCommand,itStructure);
  TMathEditor = class(TCustomControl)
  private
    FTextStyleOverride:TEditorTextStyle;
    FRoot:TMathNode;
    FFields:TList;
    FActive,FCaret,FEditCaretBefore,FActiveSlide:Integer;
    FSelected,FDragging,FKeyboardSelecting:Boolean;
    FSelectionAnchor,FSelectionFocus:Integer;
    FNormalizedRange:record First,After,Left,Right:Integer; end;
    FCellRange:record Anchor,Focus:Integer; Table:TMathNode; Cells:TRect; end;
    FDragPoint:TPoint;
    FMouseMoved:Boolean;
    FVerticalX:Integer;
    FVerticalRun:Boolean;
    FMathShortcut:string;
    procedure SetMathShortcut(const Value:string);
    function MathShortcutText(const Value:string):Boolean;
    function GetMathShortcutHint:string;
    procedure WrapMathSelection(const Prefix,Suffix:string; ReplaceContent:Boolean=False);
    procedure EnterShortcutMath;
    procedure WrapSelectionRange(const Prefix,Suffix:string; A,B:Integer);
  private
    FDocumentGesture:TDocumentGestureEvent;
    FDocumentKey:TDocumentKeyEvent;
    FDocumentText:TDocumentTextEvent;
    FSourceLink:TSourceLinkEvent;
    FGeneratedAction:TGeneratedActionEvent;
    function GeneratedAt(X,Y:Integer; out Command:string; out Target:Integer):Boolean;
  private
    FLinkClick:Boolean;
    FDefinitionStart,FDefinitionMinimum,FDefinitionSourceStart:Integer;
    FFinishingDefinition,FFocusCompletionQueued:Boolean;
    FDefinitionArgumentMenu:TPopupMenu;
    FDefinitionMenuArgument:Integer;
    procedure CompleteFocusEdit(Data:PtrInt);
    function DefinitionNodeAtCaret:TMathNode;
    function CommandNodeAtCaret:TMathNode;
    procedure DefinitionArgumentMenuClick(Sender:TObject);
    procedure SetDefinitionArgumentDefault(Index:Integer; const Value:string; Caret:Integer);
    procedure BeginDefinitionEdit;
    function CompleteDefinition(const Source:string; var Caret:Integer):string;
  private
    FLinkFirst,FLinkLast:Integer;
    FLinkTimer:TTimer;
    FLinkMouse:TPoint;
    FSourceHover:TPoint;
    FHoverPreview:TMathNode;
    FSourceFrameNode:TMathNode;
    FSourceFrameRects:TSelectionRects;
    FSourceFrameSlide:Integer;
    procedure UpdateSourceHover(X,Y:Integer);
    procedure LinkTimer(Sender:TObject);
    procedure UpdateLinkHover(CtrlPressed:Boolean);
    procedure ClearLinkHover;
  private
    FSource,FPreamble,FDirectory,FEngine,FEnvironment:string;
    FStyleSource:string;
    FCodeFields:TSourceFields;
    FStyleAnchor,FStyleFocus:Integer;
    FSelectionStyle:TTeXTextSelection;
    FRegistryReady,FSelectionStyleValid:Boolean;
    FDocumentBlocks:TStrings;
    FBeforeDeclarations,FHeadingDeclarations:string;
    FBeforeOffset:Integer;
    FSharedContext:TTeXContext;
    FSharedRevision,FSharedAlignment:QWord;
    FOwnDocumentBlocks:TStringList;
    FDocumentIndex:Integer;
    FDisplayMath,FParagraph:Boolean;
    FFormulaSourceMode,FReadOnly,FCodeOnly,FDefinitionsInCode:Boolean;
    FVisualSourceDirty,FFormattingSource:Boolean;
    FDeferLayout:Boolean;
    FSourcePreviewStart,FDiagramSourceStart,FCollapsedDiagramStart,FInlineSourceA,FInlineSourceB:Integer;
    FPreviewFrame,FPageCaptionPadding:Integer;
    FEmptyScriptStart:Integer;
    FCleaningScript:Boolean;
    FBackgroundPaint:TNotifyEvent;
    FPaintOffset:TPoint;
    FPreserveColors:Boolean;
    procedure SetPreserveColors(Value:Boolean);
    procedure SetFormulaSourceMode(Value:Boolean);
    procedure SetPreviewSourceMode(Value:Boolean; Offset:Integer; Caret:Integer=-1);
    function SourcePreviewNode:TMathNode;
    function SourceFrameRects:TSelectionRects;
    function SourceToggleAt(X,Y:Integer; out Offset:Integer; out Formula:Boolean):Boolean;
    procedure ToggleSourceAt(Offset:Integer; Formula:Boolean);
    procedure NotifySelection;
    function CurrentEmptyScript:TMathNode;
    procedure TrackEmptyScript;
    function ControlWordSuffix(const Command:string):string;
    function GetSelectionGesture:Boolean;
    procedure ProcessKeyDown(var Key:Word; Shift:TShiftState);
    procedure SetPreviewFrame(Value:Integer);
  private
    FRegistry:TMacroRegistry;
    FDraft:TParagraphDraft;
    FDelimiters:TMathDelimiters;
    FGeneratedPreview:TGeneratedPreview;
    FGeneratedAnchor,FGeneratedFocus,FGeneratedHover:Integer;
    function GeneratedCaretBounds:TRect;
    function GeneratedHit(X,Y:Integer):Integer;
    function GeneratedLinkAt(X,Y:Integer):Integer;
    function GeneratedRects:TSelectionRects;
    function GeneratedMouseDown(Button:TMouseButton; Shift:TShiftState; X,Y:Integer):Boolean;
    function GeneratedKey(var Key:Word; Shift:TShiftState):Boolean;
  private
    FContext:TTeXContext;
    FDraftPageRevision:QWord;
    FDraftWidth,FTextAreaWidth:Integer;
    FCachedHeight,FSourceFontPixels:Integer;
    FSourceFontName:string;
    FDraftDirty,FFallback:Boolean;
    FPendingEdit:TParagraphEdit;
    FFoldedRanges:TSourceRanges;
    FCommandEdit:TEdit;
    FCommandHints:TListBox;
    FHintNames:TStringList;
    procedure RefreshCommandHints;
    procedure CommandHintClick(Sender:TObject);
  private
    FIMEPreedit:string;
    {$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
    FInputHook:QObject_hookH;
    function InputMethodEvent(Sender:QObjectH; Event:QEventH):Boolean; cdecl;
    {$ENDIF}
  private
    FCommandFinishing:Boolean;
    FNormalizeOptional:Boolean;
    FOptionalResumeOffset,FOptionalResumeCaret,FNormalizeCommandStart,FOptionalCommandStart:Integer;
    FMaterializingOptional,FOptionalTransient:Boolean;
    FOptionalBefore:string;
    FOptionalBeforeCaret,FOptionalArgumentIndex:Integer;
    FLocalDocument:TTeXDocument;
    FChange,FFinish,FLayout,FSelectionChange,FFigureEdit:TNotifyEvent;
    FParagraphBreak:TNotifyEvent;
    FUndoRequested,FRedoRequested:TNotifyEvent;
    FBoundary:TParagraphBoundaryEvent;
    procedure StepLocalHistory(Undoing:Boolean);
    function PreviewContext:TTeXContext;
    procedure EnsureDraft(Deadline:QWord=0);
    procedure SetPagedEditing(Value:Boolean);
    procedure ResetHitGeometry;
    procedure InvalidateDraft;
    procedure LoadRegistry;
    function RegistryAtCaret:TMacroRegistry;
    function SourceFields:TSourceFields;
    procedure InputText(const AText:string);
    function CommandActive:Boolean; inline;
    procedure BeginCommand;
    procedure CommandKeyDown(Sender:TObject; var Key:Word; Shift:TShiftState);
    procedure CommandChanged(Sender:TObject);
    procedure CommandExit(Sender:TObject);
    function CurrentNode:TMathNode;
    function FieldBounds(Index:Integer):TRect;
    function DisplayBounds(Index:Integer):TRect;
  private
    FPreviewZoom:Double;
    FPageShifts:TPageShifts;
    FPageDesignWidth,FColumnRoom,FDocumentPoints:Integer;
    FPageShapes:TTextShapeCache;
    FPageMeasure:TPageBlock;
    FPageHeight:Integer;
    FCustomPages,FPagedEditing:Boolean;
    procedure SetPreviewZoom(Value:Double);
    function ImageTop:Integer;
    function ImageLeft:Integer;
    function AtScriptBoundary(out Target:Integer; IncludeBase:Boolean=False):Boolean;
    procedure HitField(X,Y:Integer);
    function InMath:Boolean;
    function InTextArgument:Boolean;
    procedure MovePastNode(Node:TMathNode);
    function LeaveFormula:Boolean;
    function MathSpace:Boolean;
    function DeleteStructure:Boolean;
    function DeleteEmptyFormula:Boolean;
    function DeletePreviousMacro:Boolean;
    function SelectPreviousCommand:Boolean;
    function DeleteVerbatim(Key:Word):Boolean;
    procedure RefocusEditor;
    function InsertScript(const Value:string):Boolean;
    function PlainParagraph:Boolean;
    procedure ParseSource(Reflow:Boolean=False);
    function ActiveRegions:TDraftRegions;
    function CaretRegion(const Regions:TDraftRegions):Integer;
    function ScreenSelection(A,B,Slide:Integer):TSelectionRects;
    function ClickableFieldAt(X,Y:Integer; out Space:Boolean):Integer;
    function RuleAt(X,Y:Integer):TMathNode;
    function SelectedCells(out Table:TMathNode; out TopRow,LeftCol,BottomRow,RightCol:Integer):Boolean;
    function SelectionRange(out A,B:Integer):Boolean;
    function FormatTableSelection(const Category,Prefix:string):Boolean;
    procedure ApplyTextFormat(const Category,Prefix:string; const Toggle:string='');
    procedure FocusInsertion(First,After:Integer; Kind:TInsertionTarget);
    procedure PaintSelection;
    function ActivateOptionalArgument:Boolean;
    function NativeUnitField:Boolean;
    function UnitTokenAt(Offset:Integer; out First,Last:Integer):Boolean;
    function NodeBounds(Node:TMathNode):TRect;
    function CommandContextNode(out CommandName:string):TMathNode;
    procedure PaintCommandContext;
    function PageLineBelow(const Lines:TPageLines; Bottom:Integer):Integer;
    procedure PaintPageCaptions;
    procedure PaintSourceFrame;
    procedure Commit(const AValue:string; Caret:Integer; WordEdit:Boolean=False);
    procedure SourceTreeChanged(Edit:TParagraphEdit);
    function NormalizeDiagramEdit(const Value:string; var Caret:Integer):string;
    procedure ReplaceSelection(const Value:string);
    procedure ApplyField(const Value:string; Caret:Integer);
    procedure NotifyChange;
    procedure NextField(Delta:Integer);
    procedure MoveHorizontal(Delta:Integer; ByWord:Boolean=False);
    procedure MoveLineEdge(AtEnd:Boolean);
    function FractionNeighbor(Delta:Integer):TMathNode;
    function MoveGridRow(Delta:Integer):Boolean;
    function CurrentMathGrid:TMathNode;
    function TableNode:TMathNode;
    procedure CommitTable(Node:TMathNode; const Value:string; Start,Offset:Integer; SelectionEnd:Integer=-1);
    function EnvironmentNode(const EnvironmentName:string):TMathNode;
    function ReplaceTableSelection(const Value:string):Boolean;
    function TableSelectionText:string;
    function FloatNode:TMathNode;
    function CurrentDiagramNode:TMathNode;
    function MoveTable(RowDelta,ColDelta:Integer; AtBoundary:Boolean):Boolean;
    function EditList(Key:Word):Boolean;
    function BreakEnvironmentLine(Soft:Boolean):Boolean;
    procedure SnapProseCaret(Delta:Integer);
    function GetPreferredHeight:Integer;
    function GetPreferredWidth:Integer;
    function GetMarginLeft:Integer;
    function TextLayoutWidth:Integer;
    procedure SetTextAreaWidth(Value:Integer);
    function GetReady:Boolean;
    function GetLayoutPending:Boolean;
  protected
    function SourceDisclosureBounds:TRect;
    {$IFDEF LCLgtk3}function GetClientOrigin:TPoint; override;{$ENDIF}
    procedure SendMoveSizeMessages(SizeChanged,PosChanged:Boolean); override;
    procedure WMMove(var Message:TLMMove); message LM_MOVE;
    {$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6) OR DEFINED(LCLgtk3)}
    procedure CreateWnd; override;
    {$ENDIF}
    procedure DestroyWnd; override;
    procedure WMGetDlgCode(var Message:TLMGetDlgCode); message LM_GETDLGCODE;
    procedure CMMouseLeave(var Message:TLMessage); message CM_MOUSELEAVE;
    procedure Paint; override;
    procedure PaintContinuation(Target:TCanvas; const Offset:TPoint);
    procedure MouseDown(Button:TMouseButton; Shift:TShiftState; X,Y:Integer); override;
    procedure DoContextPopup(MousePos:TPoint; var Handled:Boolean); override;
    procedure TrackSelection(Shift:TShiftState; X,Y:Integer; Finish:Boolean);
    procedure MouseMove(Shift:TShiftState; X,Y:Integer); override;
    procedure MouseUp(Button:TMouseButton; Shift:TShiftState; X,Y:Integer); override;
    procedure DblClick; override;
    function DoMouseWheel(Shift:TShiftState; WheelDelta:Integer; MousePos:TPoint):Boolean; override;
    procedure KeyDown(var Key:Word; Shift:TShiftState); override;
    procedure KeyUp(var Key:Word; Shift:TShiftState); override;
    procedure UTF8KeyPress(var UTF8Key:TUTF8Char); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    constructor Create(AOwner:TComponent); override;
    property OnBackgroundPaint:TNotifyEvent read FBackgroundPaint write FBackgroundPaint;
    property PreserveColors:Boolean read FPreserveColors write SetPreserveColors;
    destructor Destroy; override;
    procedure SetContext(const Preamble,Directory,Engine,Environment:string; DisplayMath:Boolean);
    procedure ConfigureSourceFont(SourceFont:TFont);
    procedure SetFoldedRanges(const Ranges:TSourceRanges; Offset,Count:Integer);
    function SourceFolded:Boolean;
    procedure SetPageMeasure(DesignWidth,ColumnRoom:Integer);
    procedure ConfigurePageLayout(const Shifts:TPageShifts; NewHeight:Integer);
    function PageLines:TPageLines;
    function MeasurePageBlock(var Block:TPageBlock; Deadline:QWord):Boolean;
    function PageEditingLines:TPageLines;
    function PageCaptions:TPageCaptions;
    function PageCaptionKey:string;
    function PageHovering:Boolean;
    function NativeHeight:Integer;
    function MarginNoteBounds:TRect;
    function PageSourcesExpanded:Boolean;
    property PagedEditing:Boolean read FPagedEditing write SetPagedEditing;
    procedure ConfigureTextStyle(const Style:TTeXTextStyle; TextColor:TColor);
    procedure InvalidateContext;
    procedure ReleaseRenderCache;
    procedure RefreshPreview;
    function HasDiagramPreview:Boolean;
    procedure SetDocumentContext(Blocks:TStrings; Index:Integer; SharedContext:TTeXContext=nil; const BeforeDeclarations:string=''; BeforeOffset:Integer=-1);
    procedure SetParagraphContext(Document:TTeXDocument; Index:Integer; SharedContext:TTeXContext; const Folded:TSourceRanges);
    function LoadFormula(const Source:string; out Error:string):Boolean;
    procedure LoadParagraph(const Source:string; Preview:TPicture; const LayoutXML:string=''; LayoutPage:Integer=1; const Positions:string='');
    procedure SetGeneratedPreview(Image:TPreviewImage; const LayoutXML:string=''; LayoutPage:Integer=1);
    function GeneratedTextActive:Boolean;
    function GeneratedBounds:TRect;
    procedure ClickPreview(X,Y,PreviewWidth,PreviewHeight:Integer);
    procedure SelectFormula(Index:Integer);
    function FormulaNames(Dest:TStrings):Integer;
    procedure InsertEquation(const Value:string);
    procedure ToggleSelectedMath;
    procedure ToggleSelectionSource;
    procedure SetParagraphSourceMode(Value:Boolean);
    function FinishVisualSource(Offset:Integer=-1):Integer;
    procedure SetParagraphAlignment(const Environment:string);
    procedure SetTheoremEnvironment(const Environment:string);
    function UsesAMSMath:Boolean;
    procedure SetFormulaKind(const Kind:string; InsertNew:Boolean);
    function EditGrid(Operation:Integer):Boolean;
    function CanEditGrid(Operation:Integer):Boolean;
    function EditingTable:Boolean;
    function EditingTheorem:Boolean;
    function EditingFigure:Boolean;
    function CurrentEnvironmentName:string;
    function CurrentEnvironmentSource(const EnvironmentName:string=''):string;
    procedure ReplaceEnvironment(const Value:string; const EnvironmentName:string='');
    function CurrentParagraphStyle:string;
    function EditingSourcePreview:Boolean;
    function CurrentTableSource:string;
    function EditTable(Operation:Integer):Boolean;
    procedure GetTableActions(out States:TTableActionStates);
    function SplitTableCell(Rows,Columns:Integer; Borders:Boolean):Boolean;
    function EditTableBorder(Side,Count:Integer):Boolean;
    procedure ReplaceTable(const Value:string; Row,Col:Integer);
    procedure InsertBody(const Value:string; CaretOffset:Integer=0);
    function CurrentFloatSource:string;
    function CurrentFigureSource:string;
    function CurrentBoxSource:string;
    procedure ReplaceBox(const Value:string);
    procedure EditBoxSource;
    function CurrentDiagramSource:string;
    procedure ReplaceDiagram(const Value:string);
    procedure ReplaceFloat(const Value:string);
    procedure ReplaceFigure(const Value:string);
    procedure GetSourceSelection(out Anchor,Focus:Integer);
    function SelectedSourceRanges:TSourceRanges;
    function SelectingTableCells:Boolean;
    procedure FormatText(const Command:string);
    procedure SetTextFamily(const Command:string);
    procedure ClearTextFormatting;
    procedure ToggleComment;
    function SelectionTextStyle(out Style:TTeXTextStyle):Boolean;
    function SelectionTextState:TTeXTextSelection;
    procedure SetTextSize(const Prefix:string);
    function ColorContext:string;
    procedure SetTextColor(const Value:string; Named:Boolean=False);
    function TextStyleActive(const Command:string):Boolean;
    procedure RenameCommand(const NewName:string);
    function CurrentCommandName:string;
    function CurrentCommandPath:string;
    function CurrentCommandSource:string;
    procedure ReplaceCurrentCommand(const Value:string);
    function CurrentDefinitionSource:string;
    function EditingDefinition:Boolean;
    procedure FinishDefinitionEdit;
    procedure QueueFocusCompletion;
    procedure FinishOptionalEdit;
    procedure EditDefinitionArguments(Optional:Boolean; DeleteIndex:Integer=-1);
    procedure SetDefinitionArgumentKind(Index:Integer; Optional:Boolean);
    procedure SetDefinitionArgumentDefaultValue(Index:Integer; const Value:string);
    function CommandContext(out CommandName:string; out Bounds:TRect):Boolean;
    function PrepareDefinitionArgumentMenu(X,Y:Integer):TPopupMenu;
    procedure ReplaceDefinition(const Value:string);
    procedure ToggleDefinitionSource;
    function DefinitionSourceEditing:Boolean;
    procedure WrapSelection(const Prefix,Suffix:string);
    procedure InsertAnnotation(const Command,Value:string);
    procedure LabelNames(Dest:TStrings);
    procedure CitationNames(Dest:TStrings);
    procedure TheoremNames(Dest:TStrings);
    procedure HeadingNames(Dest:TStrings);
    procedure EditAnnotation;
    function EditReferenceAt(X,Y:Integer):Boolean;
    function EditSpaceAt(X,Y:Integer):Boolean;
    function EditInputAt(X,Y:Integer):Boolean;
    procedure EditTheoremTitle;
    procedure SetHeading(const Command:string);
    property EditingMath:Boolean read InMath;
    function Formula:string;
    procedure InsertStructure(Kind:TMathKind);
    procedure InsertTeX(const Value:string);
    procedure InsertCommand(const Value:string);
    procedure FinishCommand(Refocus:Boolean=False);
    procedure FinishEmptyScript(LeavingEditor:Boolean=False);
    function MathShortcutKey(var Key:Word; Shift:TShiftState):Boolean;
    procedure CancelMathShortcut;
    property MathShortcutHint:string read GetMathShortcutHint;
    procedure Undo;
    procedure Redo;
    procedure ClipboardCommand(Key:Word);
    function SourceCaret:Integer;
    function MoveVertical(Delta:Integer; Excluded:TMathNode=nil):Boolean;
    property VerticalNavigation:Boolean read FVerticalRun;
    property MouseSelecting:Boolean read FDragging;
    property SelectionGesture:Boolean read GetSelectionGesture;
    procedure SetSourceCaret(Offset:Integer);
    procedure ClearSourceSelection;
    function SplitParagraph(out Before,After:string):Boolean;
    procedure ReplaceSource(const Value:string; Caret:Integer);
    procedure SelectField(Index:Integer);
    procedure SetFieldText(const Value:string);
    procedure BeginSelectionAt(X,Y:Integer; Shift:TShiftState);
    procedure BeginSelectionAtSource(Offset:Integer; Shift:TShiftState);
    procedure CancelSelectionDrag;
    procedure SetSourceSelection(Anchor,Focus:Integer);
    procedure SelectWord;
    procedure NormalizeSelection(var A,B:Integer);
    function SelectedRects:TSelectionRects;
    function HitOffset(X,Y:Integer):Integer;
    function LinkUnderlineRects:TSelectionRects;
    function CaretPoint:TPoint;
    function EditingFormulaBounds:TRect;
    procedure FieldNames(Dest:TStrings);
    procedure MacroNames(Dest:TStrings; ProjectOnly:Boolean=False);
    function MacroTemplate(const MacroName:string; RequiredSlot:PInteger=nil):string;
    property OnDocumentGesture:TDocumentGestureEvent read FDocumentGesture write FDocumentGesture;
    property OnDocumentKey:TDocumentKeyEvent read FDocumentKey write FDocumentKey;
    property OnDocumentText:TDocumentTextEvent read FDocumentText write FDocumentText;
    property OnGeneratedAction:TGeneratedActionEvent read FGeneratedAction write FGeneratedAction;
    property OnSourceLink:TSourceLinkEvent read FSourceLink write FSourceLink;
    property ActiveField:Integer read FActive;
    property EditCaretBefore:Integer read FEditCaretBefore;
    function WordEditPending:Boolean; inline;
    property FormattingSource:Boolean read FFormattingSource;
    property MathActive:Boolean read InMath;
    property Ready:Boolean read GetReady;
    property OnFigureEdit:TNotifyEvent read FFigureEdit write FFigureEdit;
    property OnFinish:TNotifyEvent read FFinish write FFinish;
    property OnChange:TNotifyEvent read FChange write FChange;
    property OnLayout:TNotifyEvent read FLayout write FLayout;
    property OnSelectionChange:TNotifyEvent read FSelectionChange write FSelectionChange;
    property OnParagraphBreak:TNotifyEvent read FParagraphBreak write FParagraphBreak;
    property OnBoundary:TParagraphBoundaryEvent read FBoundary write FBoundary;
    property PreviewZoom:Double read FPreviewZoom write SetPreviewZoom;
    property OnUndo:TNotifyEvent read FUndoRequested write FUndoRequested;
    property OnRedo:TNotifyEvent read FRedoRequested write FRedoRequested;
    property PreferredHeight:Integer read GetPreferredHeight;
    property PreferredWidth:Integer read GetPreferredWidth;
    property MarginLeft:Integer read GetMarginLeft;
    property TextAreaWidth:Integer read FTextAreaWidth write SetTextAreaWidth;
    property OnMouseDown;
    property OnDblClick;
    property FormulaSourceMode:Boolean read FFormulaSourceMode write SetFormulaSourceMode;
    property ReadOnly:Boolean read FReadOnly write FReadOnly;
    property DeferLayout:Boolean read FDeferLayout write FDeferLayout;
    property LayoutPending:Boolean read GetLayoutPending;
    property CodeOnly:Boolean read FCodeOnly write FCodeOnly;
    property DefinitionsInCode:Boolean read FDefinitionsInCode write FDefinitionsInCode;
    property PreviewFrame:Integer read FPreviewFrame write SetPreviewFrame;
  end;
implementation
uses StrUtils, TeXInputs, TeXEditing, TeXSectioning, ToolDialogs, MathSpacing, TeXRules, RuleDialog, DiagramPreview, MathCommands, CommandHints, CommutativeDiagrams, SourceStyle, EditorClipboard, EditorStatus, TeXSourceFormat, BeamerModel
  {$IFDEF LCLgtk2}, Gtk2, Gdk2, Glib2, Gtk2Proc{$ENDIF}
  {$IFDEF LCLgtk3}, UnicodeEdits{$ENDIF}
  {$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}, QtWidgets{$ENDIF};
var PreviewMeasureBitmap:TBitmap;
{$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
procedure TMathEditor.CreateWnd;
begin
  inherited CreateWnd;
  QWidget_setAttribute(TQtWidget(Handle).Widget,QtWA_InputMethodEnabled,not FReadOnly);
  if FReadOnly then Exit;
  FInputHook:=QObject_hook_create(TQtWidget(Handle).Widget);
  QObject_hook_hook_events(FInputHook,@InputMethodEvent);
end;
procedure TMathEditor.DestroyWnd;
begin
  CancelSelectionDrag;
  if FInputHook<>nil then QObject_hook_destroy(FInputHook); FInputHook:=nil;
  FIMEPreedit:=''; inherited DestroyWnd;
end;
function TMathEditor.InputMethodEvent(Sender:QObjectH; Event:QEventH):Boolean; cdecl;
var Committed,Preedit,Surrounding:WideString;
    Start,Count,Cursor16,A,B:Integer; Point:TPoint; R:TRect; Variant:QVariantH;
  procedure Query(Kind:QtInputMethodQuery; Data:QVariantH);
  begin
    QInputMethodQueryEvent_setValue(QInputMethodQueryEventH(Event),Kind,Data); QVariant_Destroy(Data);
  end;
begin
  Result:=False;
  if QEvent_type(Event)=QEventInputMethodQuery then begin
    Point:=CaretPoint; R:=Rect(Point.X,Point.Y-10,Point.X+3,Point.Y+12);
    Surrounding:=UTF8Decode(FSource); Cursor16:=Length(UTF8Decode(Copy(FSource,1,SourceCaret)));
    Query(QtImEnabled,QVariant_Create(True)); Query(QtImCursorRectangle,QVariant_Create(PRect(@R)));
    Query(QtImSurroundingText,QVariant_Create(PWideString(@Surrounding)));
    Variant:=QVariant_Create(Int64(Cursor16)); Query(QtImCursorPosition,Variant);
    Query(QtImAnchorPosition,QVariant_Create(Int64(Cursor16)));
    QEvent_accept(Event); Exit(True);
  end;
  if QEvent_type(Event)<>QEventInputMethod then Exit;
  QInputMethodEvent_commitString(QInputMethodEventH(Event),@Committed);
  QInputMethodEvent_preeditString(QInputMethodEventH(Event),@Preedit);
  FIMEPreedit:=UTF8Encode(Preedit);
  Start:=QInputMethodEvent_replacementStart(QInputMethodEventH(Event));
  Count:=QInputMethodEvent_replacementLength(QInputMethodEventH(Event));
  if (Committed<>'') or (Count>0) then begin
    if (Count>0) and not CommandActive then begin
      Surrounding:=UTF8Decode(FSource); Cursor16:=Length(UTF8Decode(Copy(FSource,1,SourceCaret)));
      Start:=EnsureRange(Cursor16+Start,0,Length(Surrounding)); Count:=EnsureRange(Count,0,Length(Surrounding)-Start);
      A:=Length(UTF8Encode(Copy(Surrounding,1,Start))); B:=Length(UTF8Encode(Copy(Surrounding,1,Start+Count)));
      SetSourceSelection(A,B); if Committed='' then ReplaceSelection('');
    end;
    if Committed<>'' then InputText(UTF8Encode(Committed));
  end;
  { Lazarus 4.0's Qt SlotInputMethod decodes a WideString as UTF-8; the
    low byte of U+4E0D becomes VK_RETURN. Consume the real commit directly. }
  Invalidate; QEvent_accept(Event); Result:=True;
end;
{$ENDIF}
{$IFDEF LCLgtk3}
procedure TMathEditor.CreateWnd;
begin inherited CreateWnd; ConfigurePreviewPainting(Self); end;
function TMathEditor.GetClientOrigin:TPoint;
begin if not PreviewNativeClientOrigin(Self,Result) then Result:=inherited GetClientOrigin; end;
{$ENDIF}
procedure TMathEditor.SetFoldedRanges(const Ranges:TSourceRanges; Offset,Count:Integer);
var Local:TSourceRanges; I:Integer; Same:Boolean;
begin
  Local:=ClipSourceRanges(Ranges,Offset,Count); Same:=Length(Local)=Length(FFoldedRanges);
  if Same then for I:=0 to High(Local) do
    if (Local[I].Start<>FFoldedRanges[I].Start) or (Local[I].Finish<>FFoldedRanges[I].Finish) then begin Same:=False; Break; end;
  if Same then Exit; FFoldedRanges:=Local;
  if FRoot<>nil then ParseSource;
end;
function TMathEditor.SourceFolded:Boolean;
begin Result:=SourceCovered(FSource,FFoldedRanges); end;
procedure TMathEditor.ConfigureSourceFont(SourceFont:TFont);
begin
  if (FSourceFontName=SourceFont.Name) and (FSourceFontPixels=Abs(SourceFont.Height)) then Exit;
  FSourceFontName:=SourceFont.Name; FSourceFontPixels:=Abs(SourceFont.Height);
  if FCommandEdit<>nil then begin FCommandEdit.Font.Assign(SourceFont); FCommandEdit.Font.Style:=[]; end;
  InvalidateDraft; Invalidate;
end;
procedure TMathEditor.ResetHitGeometry;
begin FSourceFrameNode:=nil; FSourceFrameRects:=nil; FDelimiters.Clear; end;
procedure TMathEditor.InvalidateDraft;
begin FDraftDirty:=True; FPendingEdit:=peRebuild; FCachedHeight:=0; ResetHitGeometry; end;
function TMathEditor.WordEditPending:Boolean;
begin Result:=FPendingEdit=peWord; end;
procedure TMathEditor.WMMove(var Message:TLMMove);
var Position:TPoint;
begin
  if PreviewMovePosition(Self,Message,Position) then SetBounds(Position.X,Position.Y,Width,Height)
  else inherited WMMove(Message);
end;
procedure TMathEditor.SendMoveSizeMessages(SizeChanged,PosChanged:Boolean);
begin
  inherited SendMoveSizeMessages(SizeChanged,PosChanged and
    (Left>=Low(SmallInt)) and (Left<=High(SmallInt)) and
    (Top>=Low(SmallInt)) and (Top<=High(SmallInt)));
end;
{$IFDEF LCLgtk2}
function ReleaseKeyTarget(Data:gpointer):gboolean; cdecl;
begin g_object_unref(Data); Result:=False; end;
{$ENDIF}
{$IF NOT (DEFINED(LCLqt5) OR DEFINED(LCLqt6))}
procedure TMathEditor.DestroyWnd;
{$IFDEF LCLgtk2}var Event:PGdkEvent; Target:PGtkWidget;{$ENDIF}
begin
  {$IFDEF LCLgtk2}
  { GTK2 checks the focused child again after dispatching a key. Replacing
    paragraphs can reparent the editor during that same event. }
  if not FReadOnly and HandleAllocated then begin
    Event:=gtk_get_current_event;
    if Event<>nil then try
      if Event^._type in [GDK_KEY_PRESS,GDK_KEY_RELEASE] then begin
        Target:=FindFocusWidget(PGtkWidget(Handle));
        if Target<>nil then g_idle_add(@ReleaseKeyTarget,g_object_ref(Target));
      end;
    finally gdk_event_free(Event); end;
  end;
  {$ENDIF}
  { GTK3 releases capture after freeing its native widget. Release it while
    the handle is valid, including when a preview is rebuilt or reparented. }
  CancelSelectionDrag; inherited DestroyWnd;
end;
{$ENDIF}
constructor TMathEditor.Create(AOwner:TComponent);
begin
  inherited Create(AOwner);
  Color:=clWhite; Height:=160; Width:=700; TabStop:=True; Cursor:=crIBeam;
  FFields:=TList.Create; FRegistry:=TMacroRegistry.Create;
  FDraft:=TParagraphDraft.Create; FDraftDirty:=True;
  DoubleBuffered:=False;
  FPreviewZoom:=1;
  FOwnDocumentBlocks:=TStringList.Create; FDocumentBlocks:=FOwnDocumentBlocks; FDocumentIndex:=-1;
  FSourcePreviewStart:=-1; FDiagramSourceStart:=-1; FCollapsedDiagramStart:=-1;
  FSelectionAnchor:=-1; FSelectionFocus:=-1; FOptionalResumeOffset:=-1; FNormalizeCommandStart:=-1; FOptionalCommandStart:=-1; FEmptyScriptStart:=-1;
  FLinkFirst:=-1; FLinkLast:=-1; FLinkMouse:=Point(-1,-1);
  FSourceHover:=Point(-1,-1); FDraft.SourceHover:=FSourceHover;
  FLinkTimer:=TTimer.Create(Self); FLinkTimer.Enabled:=False; FLinkTimer.Interval:=50; FLinkTimer.OnTimer:=@LinkTimer;
  FInlineSourceA:=-1; FActive:=0; FEngine:='pdflatex'; FDirectory:=GetCurrentDir;
  FDefinitionStart:=-1;
  FDefinitionSourceStart:=-1;
  FGeneratedAnchor:=-1; FGeneratedHover:=-1;
  ControlStyle:=ControlStyle+[csOpaque];
end;
destructor TMathEditor.Destroy;
begin
  Application.RemoveAsyncCalls(Self);
  CancelSelectionDrag;
  FLinkTimer.Enabled:=False;
  {$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
  if FInputHook<>nil then QObject_hook_destroy(FInputHook); FInputHook:=nil;
  {$ENDIF}
  FCommandFinishing:=True; if FCommandEdit<>nil then FCommandEdit.OnExit:=nil;
  FCodeFields.Free; FRoot.Free; FFields.Free; FRegistry.Free; FLocalDocument.Free;
  FTextStyleOverride.Free;
  FHintNames.Free; FContext.Free; FDraft.Free; FGeneratedPreview.Free; FOwnDocumentBlocks.Free;
  inherited Destroy;
end;
function TMathEditor.CommandActive:Boolean;
begin Result:=(FCommandEdit<>nil) and FCommandEdit.Visible; end;
procedure TMathEditor.BeginCommand;
var R:TRect; Form:TCustomForm;
begin
  if CommandActive then Exit;
  FreeAndNil(FHintNames);
  if FCommandEdit=nil then begin
    { Preview cards never type commands. Create a native input widget only
      when an editable view actually starts entering one. }
    FCommandEdit:=TEdit.Create(Self); FCommandEdit.Visible:=False; FCommandEdit.Parent:=Self;
    if FSourceFontName<>'' then FCommandEdit.Font.Name:=FSourceFontName else FCommandEdit.Font.Name:='monospace';
    if FSourceFontPixels>0 then FCommandEdit.Font.Height:=-FSourceFontPixels else FCommandEdit.Font.Size:=10;
    FCommandEdit.OnKeyDown:=@CommandKeyDown; FCommandEdit.OnChange:=@CommandChanged;
    FCommandEdit.OnExit:=@CommandExit;
    FCommandEdit.Hint:='Enter accepts the selected suggestion; Space inserts the typed command and a space; Escape cancels.'; FCommandEdit.ShowHint:=True;
    ApplyTheme(FCommandEdit);
  end;
  R:=DisplayBounds(FActive);
  FCommandEdit.SetBounds(EnsureRange(R.Left,0,Max(0,ClientWidth-260)),
    EnsureRange(R.Top,0,Max(0,ClientHeight-28)),Min(260,ClientWidth),28);
  FCommandEdit.Text:='\'; FCommandEdit.Visible:=True; FCommandEdit.BringToFront;
  Form:=GetParentForm(Self);
  if (Form<>nil) and Form.Active and FCommandEdit.CanFocus then FCommandEdit.SetFocus;
  FCommandEdit.SelStart:=1; FCommandEdit.SelLength:=0;
end;
procedure TMathEditor.RefocusEditor;
var Form:TCustomForm;
begin
  Form:=GetParentForm(Self);
  { Qt can report CanFocus for a hidden or inactive parent. Completion must
    not force native focus back into such an editor. }
  if (Form<>nil) and Form.Visible and Form.Active and Showing and CanFocus then SetFocus;
end;
procedure TMathEditor.RefreshCommandHints;
var Suggestion,Prefix:string; I:Integer; Origin:TPoint; Scope:TMacroRegistry;
begin
  if not Showing then begin if FCommandHints<>nil then FCommandHints.Visible:=False; Exit; end;
  if FCommandHints=nil then begin
    FCommandHints:=TListBox.Create(Self); FCommandHints.Name:='CommandSuggestions'; FCommandHints.Parent:=GetParentForm(Self);
    {$IFDEF LCLgtk3}FCommandHints.Style:=lbOwnerDrawFixed; FCommandHints.ItemHeight:=20;{$ENDIF}
    FCommandHints.Visible:=False; FCommandHints.TabStop:=False; FCommandHints.OnClick:=@CommandHintClick;
  end;
  LoadRegistry;
  if FHintNames=nil then begin
    FHintNames:=TStringList.Create; Scope:=FRegistry;
    if FCodeOnly then begin Scope:=TMacroRegistry.Create; Scope.Load('',FDirectory); end;
    try CollectCommandHints(Scope,Copy(FSource,1,SourceCaret),InMath and not InTextArgument,FHintNames);
    finally if Scope<>FRegistry then Scope.Free; end;
  end;
  Prefix:=FCommandEdit.Text; FCommandHints.Items.BeginUpdate;
  try
    ClearListBox(FCommandHints);
    if FHintNames.IndexOf(Prefix)>=0 then FCommandHints.Items.Add(Prefix);
    for I:=0 to FHintNames.Count-1 do begin
      Suggestion:=FHintNames[I];
      if (Copy(Suggestion,1,Length(Prefix))=Prefix) and (Suggestion<>Prefix) then
        FCommandHints.Items.Add(Suggestion);
    end;
  finally FCommandHints.Items.EndUpdate; end;
  if FCommandHints.Items.Count=0 then begin FCommandHints.Visible:=False; Exit; end;
  Origin:=FCommandHints.Parent.ScreenToClient(FCommandEdit.ClientToScreen(Point(0,FCommandEdit.Height)));
  FCommandHints.SetBounds(Origin.X,Origin.Y,260,Min(140,FCommandHints.Items.Count*20+8));
  FCommandHints.Visible:=(Length(Prefix)>1) and (FCommandHints.Items.Count>0);
  FCommandHints.ItemIndex:=0; FCommandHints.BringToFront;
end;
procedure TMathEditor.CommandHintClick(Sender:TObject);
begin
  if (FCommandHints=nil) or (FCommandHints.ItemIndex<0) then Exit;
  FCommandFinishing:=True;
  try FCommandEdit.Text:=FCommandHints.Items[FCommandHints.ItemIndex]; finally FCommandFinishing:=False; end;
  FinishCommand(True);
end;
procedure TMathEditor.CommandChanged(Sender:TObject);
var HadFocus:Boolean; I:Integer; Value,Cmd:string;
  procedure FinishAt(After:Integer);
  var Key:TUTF8Char; Count:Integer;
  begin
    FCommandFinishing:=True;
    try FCommandEdit.Text:=Copy(Value,1,After-1); finally FCommandFinishing:=False; end;
    FinishCommand(True);
    while After<=Length(Value) do begin
      Count:=Max(1,UTF8CodepointSize(PChar(Value)+After-1));
      Key:=Copy(Value,After,Count); Inc(After,Count); UTF8KeyPress(Key);
    end;
  end;
begin
  if FCommandFinishing or not CommandActive then Exit;
  RefreshCommandHints; Value:=FCommandEdit.Text;
  if Value='\\' then begin FinishCommand(True); Exit; end;
  if Copy(Value,1,7)='\begin{' then begin
    I:=7; Cmd:=ReadTeXGroup(Value,I,'{','}');
    if (Cmd<>'') and (Copy(Value,I-1,1)='}') then FinishAt(I);
    Exit;
  end;
  if Pos('\left',Value)=1 then begin
    if MatchingRight(Value)<>'' then FinishCommand(True);
    Exit;
  end;
  if Value<>'' then begin
    I:=1; Cmd:=ReadBodyCommand(Value,I);
    if (I<=2) or (I>Length(Value)) or not (Value[2] in ['a'..'z','A'..'Z','@']) then Exit;
    if IsInlineLiteral(Cmd) and not (Value[I] in [' ',#9,#10,#13]) then begin
      SkipInlineOptions(Value,Cmd,I);
      if I>Length(Value) then Exit;
      Inc(I,Max(1,UTF8CodepointSize(PChar(Value)+I-1)));
    end;
    FinishAt(I); Exit;
  end;
  HadFocus:=FCommandEdit.Focused; FCommandFinishing:=True;
  try FCommandEdit.Visible:=False; finally FCommandFinishing:=False; end;
  if HadFocus then RefocusEditor;
end;
procedure TMathEditor.CommandKeyDown(Sender:TObject; var Key:Word; Shift:TShiftState);
begin
  if (FCommandHints<>nil) and FCommandHints.Visible then begin
    if Key in [VK_UP,VK_DOWN] then begin FCommandHints.ItemIndex:=EnsureRange(FCommandHints.ItemIndex+IfThen(Key=VK_UP,-1,1),0,FCommandHints.Items.Count-1); Key:=0; Exit; end;
    if Key in [VK_TAB,VK_RETURN] then begin CommandHintClick(FCommandHints); Key:=0; Exit; end;
  end;
  if Key=VK_ESCAPE then
  begin
    if FCommandHints<>nil then FCommandHints.Visible:=False;
    FCommandFinishing:=True;
    try FCommandEdit.Visible:=False; finally FCommandFinishing:=False; end;
    Key:=0; RefocusEditor;
  end
  else if (Key=VK_RETURN) or (Key=VK_SPACE) then
  begin
    if (Key=VK_SPACE) and (FCommandEdit.Text='\') then begin
      FCommandFinishing:=True;
      try FCommandEdit.Text:='\ '; finally FCommandFinishing:=False; end;
      FinishCommand(True); Key:=0; Exit;
    end;
    FinishCommand(True);
    Key:=0;
  end;
end;
procedure TMathEditor.CommandExit(Sender:TObject);
begin
  if (FCommandHints<>nil) and FCommandHints.Visible and PtInRect(FCommandHints.ClientRect,FCommandHints.ScreenToClient(Mouse.CursorPos)) then Exit;
  QueueFocusCompletion;
end;
function TMathEditor.ControlWordSuffix(const Command:string):string;
var Space:THorizontalSpace; Alignment:TParagraphAlignment;
begin
  if NativeUnitField then Exit('');
  if InMath or ReadHorizontalSpace(Command,Space) or (Command='\hskip') or (Command='\kern') or
     ReadParagraphAlignment(Copy(Command,2,MaxInt),Alignment) or (Command='\protect') or (Command='\relax') then Result:=' '
  else Result:='{}';
end;
procedure TMathEditor.FinishCommand(Refocus:Boolean);
var Value:string;
begin
  if FCommandFinishing or not CommandActive then Exit;
  if FCommandHints<>nil then FCommandHints.Visible:=False;
  FCommandFinishing:=True;
  try
    Value:=FCommandEdit.Text; FCommandEdit.Visible:=False;
    if (Value='\') or (Value='\\') then
    begin
      if InMath then Value:='\backslash ' else Value:='\textbackslash{}';
    end;
    if Value<>'' then InsertCommand(Value);
  finally FCommandFinishing:=False; end;
  if Refocus then RefocusEditor;
end;
function ContainingFormula(Node:TMathNode):TMathNode;
begin
  Result:=Node;
  while (Result<>nil) and (Result.Kind<>mkFormula) do Result:=Result.Parent;
end;
{ A selection covering a complete formula edits its contents inside the delimiters. }
function SelectedFormula(Root:TMathNode; var A,B:Integer; WholeOnly:Boolean=True):TMathNode;
var Index:TMathSourceIndex;
  function Find(Node:TMathNode):TMathNode;
  var I,First,Last:Integer;
  begin
    Result:=nil; First:=Node.SourceStart; Last:=First+MathSourceLength(Node);
    if (A<First) or (B>Last) then Exit;
    if (Node.Kind=mkFormula) and (A=First) and (B=Last) then begin
      Inc(A,Length(Node.Prefix)); Dec(B,Length(Node.Suffix)); Exit(Node);
    end;
    for I:=0 to Node.Children.Count-1 do begin
      Result:=Find(TMathNode(Node.Children[I])); if Result<>nil then Exit;
    end;
    if not WholeOnly and (Node.Kind=mkFormula) and
       (A>=First+Length(Node.Prefix)) and (B<=Last-Length(Node.Suffix)) then Result:=Node;
  end;
begin
  if Root=nil then Exit(nil);
  Index:=TMathSourceIndex.ForRead(Root);
  try Result:=Find(Root); finally Index.Free; end;
end;
procedure TMathEditor.ToggleSelectedMath;
var N:TMathNode; A,B,Swap:Integer; Value:string;
begin
  GetSourceSelection(A,B); if A>B then begin Swap:=A; A:=B; B:=Swap; end;
  N:=nil; if A<>B then N:=SelectedFormula(FRoot,A,B);
  if N=nil then N:=ContainingFormula(CurrentNode);
  if N<>nil then begin
    A:=N.SourceStart; B:=A+MathSourceLength(N);
    Value:=N.BodySource(FSource);
    Commit(ReplaceSourceRange(FSource,A,B,Value),A+Length(Value));
    SetSourceSelection(A,A+Length(Value));
  end else begin
    Value:=Copy(FSource,A+1,B-A); if Value='' then Value:=' ';
    Commit(Copy(FSource,1,A)+'$'+Value+'$'+Copy(FSource,B+1,MaxInt),A+1);
    SetSourceSelection(A+1,A+Length(Value)+1);
  end;
  RefocusEditor; NotifySelection;
end;
procedure TMathEditor.ToggleSelectionSource;
var A,B,Caret,PreviousA,PreviousB:Integer; N,Target:TMathNode; SourceIndex:TMathSourceIndex;
  procedure Balance(Node:TMathNode);
  var I,L,R:Integer; Opaque:Boolean;
  begin
    L:=Node.SourceStart; R:=L+MathSourceLength(Node);
    if (A>=R) or (B<=L) then Exit;
    Opaque:=(Node.Kind in [mkCommand,mkTextCommand,mkDefinition,mkUnknownCommand,mkComment,mkVerbatim,
      mkTable,mkMatrix,mkAligned,mkCases]) or IsVerbatimField(Node);
    if Opaque or (A<MathSourceOffset(Node)) or (B>R-Length(Node.Suffix)) then begin
      A:=Min(A,L); B:=Max(B,R);
    end;
    if not Opaque then for I:=0 to Node.Children.Count-1 do Balance(TMathNode(Node.Children[I]));
  end;
begin
  Caret:=SourceCaret;
  if not SelectionRange(A,B) then begin
    N:=CurrentNode;
    while N<>nil do begin
      if (N.Kind=mkDiagram) or ((N.Kind=mkUnknownCommand) and IsDiagramSource(N.TeX)) then begin
        ToggleSourceAt(N.SourceStart,False); Exit;
      end;
      N:=N.Parent;
    end;
    if InMath then begin FormulaSourceMode:=not FormulaSourceMode; Exit; end;
  end;
  if FInlineSourceA>=0 then begin FInlineSourceA:=-1; ParseSource; SetSourceCaret(Caret); if Assigned(FLayout) then FLayout(Self); Exit; end;
  GetSourceSelection(A,B);
  if A>B then begin PreviousA:=A; A:=B; B:=PreviousA; end;
  if A=B then begin
    N:=CurrentNode; Target:=N;
    while N<>nil do begin
      if (N.Kind in [mkFormula,mkDefinition,mkCommand,mkUnknownCommand,mkEnvironment,mkTable,mkVerbatim]) or
        ((N.Kind=mkGroup) and IsVerbatimField(N)) then begin Target:=N; Break; end;
      N:=N.Parent;
    end;
    if Target=nil then Exit; A:=Target.SourceStart; B:=A+MathSourceLength(Target);
  end;
  SourceIndex:=TMathSourceIndex.Create(FRoot);
  try repeat PreviousA:=A; PreviousB:=B; Balance(FRoot); until (A=PreviousA) and (B=PreviousB);
  finally SourceIndex.Free; end;
  FInlineSourceA:=A; FInlineSourceB:=B; ParseSource; SetSourceCaret(EnsureRange(Caret,A,B));
  if Assigned(FLayout) then FLayout(Self);
end;
procedure TMathEditor.SetParagraphSourceMode(Value:Boolean);
var A,B:Integer;
begin
  if not FParagraph or (FCodeOnly=Value) then Exit;
  if Value then FinishVisualSource;
  FinishCommand; FinishDefinitionEdit; GetSourceSelection(A,B);
  FCodeOnly:=Value; FInlineSourceA:=-1; FFormulaSourceMode:=False;
  FSourcePreviewStart:=-1; FDiagramSourceStart:=-1;
  ParseSource; SetSourceSelection(A,B);
  if Assigned(FLayout) then FLayout(Self);
  NotifySelection;
end;
procedure TMathEditor.SetContext(const Preamble,Directory,Engine,Environment:string; DisplayMath:Boolean);
var Reparse:Boolean; Anchor,Focus:Integer;
begin
  if (FPreamble<>Preamble) or (FDirectory<>Directory) or (FEngine<>Engine) then begin
    FRegistryReady:=False; FDocumentPoints:=0; FPageShapes:=nil;
  end;
  if FRegistryReady and (FEnvironment=Environment) and (FDisplayMath=DisplayMath) then Exit;
  FreeAndNil(FCodeFields); FSelectionStyleValid:=False;
  Reparse:=(FRoot<>nil) and (FEngine<>Engine) and (Pos('\if',FSource)>0) and not FCodeOnly;
  if Reparse then GetSourceSelection(Anchor,Focus);
  FPreamble:=Preamble; FDirectory:=Directory; FEngine:=Engine;
  FEnvironment:=Environment; FDisplayMath:=DisplayMath;
  FreeAndNil(FHintNames); InvalidateDraft;
  if Reparse then begin ParseSource; SetSourceSelection(Anchor,Focus); end;
end;
procedure TMathEditor.InvalidateContext;
begin
  FreeAndNil(FCodeFields); FRegistryReady:=False; FSelectionStyleValid:=False; FPageShapes:=nil;
  if FContext<>nil then FContext.Invalidate;
  InvalidateDraft;
end;
procedure TMathEditor.RefreshPreview;
begin InvalidateDraft; Invalidate; end;
function TMathEditor.HasDiagramPreview:Boolean;
  function Contains(Box:TDraftBox):Boolean;
  var I:Integer;
  begin
    Result:=False; if Box=nil then Exit;
    if Box.DiagramContent then Exit(True);
    for I:=0 to Box.Children.Count-1 do if Contains(TDraftBox(Box.Children[I])) then Exit(True);
  end;
begin Result:=(FDraft<>nil) and Contains(FDraft.RootBox); end;
procedure TMathEditor.ReleaseRenderCache;
begin
  { Off-screen cards keep their measured height. Layout must not recreate
    their drawing trees on every edit elsewhere in the document. }
  if (FDraft=nil) and (FRegistry=nil) and (FContext=nil) and (FGeneratedPreview=nil) then Exit;
  FLinkTimer.Enabled:=False; FHoverPreview:=nil; FSourceHover:=Point(-1,-1); ClearLinkHover;
  ResetHitGeometry;
  FreeAndNil(FDraft); FreeAndNil(FGeneratedPreview); FreeAndNil(FContext); FDraftDirty:=True;
  FPageMeasure:=Default(TPageBlock);
  if FReadOnly then begin FreeAndNil(FRegistry); FRegistryReady:=False; end;
end;
procedure TMathEditor.SetPreviewFrame(Value:Integer);
begin if Value=FPreviewFrame then Exit; FPreviewFrame:=Value; Invalidate; end;
procedure TMathEditor.NotifySelection;
var N:TMathNode;
begin
  if not SelectionGesture then FinishEmptyScript;
  if not FMaterializingOptional and not SelectionGesture then begin
    N:=CurrentNode;
    while (N<>nil) and (N.Kind<>mkOptional) do N:=N.Parent;
    if (FOptionalCommandStart>=0) and ((N=nil) or (N.Parent=nil) or
       (MathSourceOffset(N.Parent)-Length(N.Parent.Prefix)<>FOptionalCommandStart) or
       (N.Parent.Children.IndexOf(N)<>FOptionalArgumentIndex)) then begin
      FinishOptionalEdit; N:=CurrentNode;
      while (N<>nil) and (N.Kind<>mkOptional) do N:=N.Parent;
    end;
    if SuppliedDefault(N) and (N.Parent<>nil) and (N.Parent.Kind in [mkCommand,mkEnvironment]) then begin
      FOptionalCommandStart:=MathSourceOffset(N.Parent)-Length(N.Parent.Prefix);
      FOptionalArgumentIndex:=N.Parent.Children.IndexOf(N);
    end;
  end;
  if SourceCaret<>FOptionalResumeOffset then FOptionalResumeOffset:=-1;
  if (FDefinitionStart>=0) and not FFinishingDefinition then begin
    N:=DefinitionNodeAtCaret;
    if (N=nil) or (N.SourceStart<>FDefinitionStart) then FinishDefinitionEdit;
  end;
  if FFormulaSourceMode and FParagraph and not FReadOnly and not EditingSourcePreview then begin SetFormulaSourceMode(False); Exit; end;
  if Assigned(FSelectionChange) then FSelectionChange(Self);
end;
function TMathEditor.CurrentEmptyScript:TMathNode;
var Argument:TMathNode;
begin
  Result:=CurrentNode;
  while Result<>nil do begin
    if (Result.Kind=mkGroup) and (Result.Prefix<>'') and (Result.Prefix[1] in ['^','_']) and
       (Result.Children.Count=1) then begin
      Argument:=TMathNode(Result.Children[0]);
      if (Argument.Kind=mkGroup) and (Argument.Prefix='{') and (Argument.Suffix='}') and
         (Trim(Copy(Argument.TeX,2,MathSourceLength(Argument)-2))='') then Exit;
    end;
    Result:=Result.Parent;
  end;
end;
procedure TMathEditor.TrackEmptyScript;
var Node:TMathNode;
begin
  FEmptyScriptStart:=-1; if FCodeOnly or FFormulaSourceMode then Exit;
  Node:=CurrentEmptyScript;
  if Node<>nil then FEmptyScriptStart:=Node.SourceStart;
end;
procedure TMathEditor.FinishEmptyScript(LeavingEditor:Boolean);
var Node:TMathNode; Start,After,Caret,Anchor,Focus:Integer; Value:string; Index:TMathSourceIndex; Selected:Boolean;
  function Find(N:TMathNode):TMathNode;
  var I:Integer;
  begin
    Result:=nil;
    if (N.Kind=mkGroup) and (N.Prefix<>'') and (N.Prefix[1] in ['^','_']) and
       (N.SourceStart=Start) then Exit(N);
    for I:=0 to N.Children.Count-1 do begin Result:=Find(TMathNode(N.Children[I])); if Result<>nil then Exit; end;
  end;
  function Shift(Offset:Integer):Integer;
  begin
    Result:=Offset;
    if Offset>=After then Dec(Result,After-Start) else if Offset>Start then Result:=Start;
  end;
begin
  if FCleaningScript or FReadOnly or FCodeOnly or FFormulaSourceMode or (FRoot=nil) or SelectionGesture then Exit;
  if (FSelectionAnchor>=0) and ((FSelectionFocus<0) or (FSelectionFocus<>FSelectionAnchor)) then Exit;
  Node:=CurrentEmptyScript; Start:=FEmptyScriptStart;
  if not LeavingEditor and (Node<>nil) and (Node.SourceStart=Start) then Exit;
  FEmptyScriptStart:=-1;
  if Start>=0 then begin
    Index:=TMathSourceIndex.Create(FRoot);
    try Node:=Find(FRoot); finally Index.Free; end;
    if Node<>nil then begin
      Value:=Trim(Copy(Node.TeX,Length(Node.Prefix)+1,MaxInt));
      if (Length(Value)>=2) and (Value[1]='{') and (Value[Length(Value)]='}') and
         (Trim(Copy(Value,2,Length(Value)-2))='') then begin
        After:=Start+MathSourceLength(Node); Caret:=Shift(SourceCaret);
        Anchor:=Shift(FSelectionAnchor); Focus:=Shift(FSelectionFocus); Selected:=FSelected;
        Value:=ReplaceSourceRange(FSource,Start,After);
        FCleaningScript:=True;
        try Commit(Value,Caret); FSelectionAnchor:=Anchor; FSelectionFocus:=Focus; FSelected:=Selected;
        finally FCleaningScript:=False; end;
      end;
    end;
  end;
  if not LeavingEditor then TrackEmptyScript;
end;
function TMathEditor.GetSelectionGesture:Boolean;
begin Result:=FDragging or FKeyboardSelecting; end;
procedure TMathEditor.SetFormulaSourceMode(Value:Boolean);
begin SetPreviewSourceMode(Value,-1); end;
procedure TMathEditor.SetPreviewSourceMode(Value:Boolean; Offset:Integer; Caret:Integer);
var A,B:Integer; N:TMathNode;
begin
  if Value=FFormulaSourceMode then Exit; FinishCommand;
  if Value and FParagraph then begin
    if Offset<0 then begin
      N:=CurrentNode; while (N<>nil) and not IsSourcePreviewNode(N) do N:=N.Parent;
      if N=nil then Exit;
      Offset:=N.SourceStart;
    end;
    FSourcePreviewStart:=Offset;
  end;
  GetSourceSelection(A,B);
  if Caret>=0 then begin A:=Caret; B:=Caret; end;
  FFormulaSourceMode:=Value;
  ParseSource; SetSourceSelection(A,B);
  if Assigned(FLayout) then FLayout(Self);
  NotifySelection;
end;
procedure TMathEditor.ToggleSourceAt(Offset:Integer; Formula:Boolean);
var Caret,I:Integer; N:TMathNode; Picture:Boolean;
begin
  FVerticalRun:=False;
  Offset:=FinishVisualSource(Offset);
  if not Formula then for I:=0 to FFields.Count-1 do begin
    N:=TMathNode(FFields[I]);
    while (N<>nil) and (N.Kind<>mkDefinition) do N:=N.Parent;
    if (N<>nil) and (N.SourceStart=Offset) then begin
      SetSourceCaret(MathSourceOffset(TMathNode(N.Children[1]))); ToggleDefinitionSource; Exit;
    end;
  end;
  if Formula then begin
    if FFormulaSourceMode and (not FParagraph or (Offset=FSourcePreviewStart)) then
      SetFormulaSourceMode(False)
    else begin
      if FFormulaSourceMode then SetFormulaSourceMode(False);
      N:=nil;
      if FParagraph then for I:=0 to FFields.Count-1 do begin
        N:=TMathNode(FFields[I]);
        while (N<>nil) and (not IsSourcePreviewNode(N) or (N.SourceStart<>Offset)) do N:=N.Parent;
        if (N<>nil) and (N.SourceStart=Offset) then Break;
        N:=nil;
      end;
      Caret:=-1;
      if FParagraph then begin
        if N=nil then Exit;
        if (N.Kind=mkFormula) or IsProseGroup(N) then begin
          if (SourceCaret<Offset+Length(N.Prefix)) or (SourceCaret>Offset+MathSourceLength(N)-Length(N.Suffix)) then
            Caret:=Offset+Length(N.Prefix);
        end else if (SourceCaret<=Offset) or (SourceCaret>=Offset+MathSourceLength(N)) then
          Caret:=Offset+Max(1,Length(N.Prefix));
      end;
      SetPreviewSourceMode(True,Offset,Caret);
    end;
    Exit;
  end;
  FinishCommand; Caret:=SourceCaret;
  Picture:=False;
  for I:=0 to FFields.Count-1 do begin
    N:=TMathNode(FFields[I]);
    while N<>nil do begin
      if (N.Kind=mkUnknownCommand) and not N.SourceEditing and
        (N.SourceStart=Offset) and IsDiagramSource(N.TeX) then Picture:=True;
      N:=N.Parent;
    end;
  end;
  if Picture and not FPagedEditing then begin
    if FCollapsedDiagramStart=Offset then FCollapsedDiagramStart:=-1 else FCollapsedDiagramStart:=Offset;
  end else if FDiagramSourceStart=Offset then FDiagramSourceStart:=-1 else FDiagramSourceStart:=Offset;
  ParseSource; SetSourceCaret(Caret);
  if Assigned(FLayout) then FLayout(Self); NotifySelection;
end;
function TMathEditor.SourcePreviewNode:TMathNode;
var N:TMathNode;
begin
  Result:=nil;
  if (FDraft<>nil) and (FDraft.PinnedSourceOffset>0) then Exit;
  N:=FHoverPreview;
  if (N=nil) and InMath then N:=CurrentNode;
  while N<>nil do begin
    if (N.Kind=mkDiagram) or ((N.Kind=mkUnknownCommand) and IsDiagramSource(N.TeX)) then Exit(nil);
    if (N.Kind=mkFormula) or ((Result=nil) and IsSourcePreviewNode(N)) then Result:=N;
    if N.HasDefinitionFields and (Result<>nil) and
      (MathSourceOffset(Result)<MathSourceOffset(TMathNode(N.Children[1]))) then Result:=N;
    N:=N.Parent;
  end;
  if (Result=nil) and not FParagraph and InMath then Result:=FRoot;
  if (Result<>nil) and (Result.SourcePreview<>nil) then Result:=nil;
end;
function TMathEditor.SourceFrameRects:TSelectionRects;
var N,Last:TMathNode; I,A,Slide,Distance,Best:Integer; R:TRect; Bounds:TVectorImageBounds;
    Regions:TDraftRegions; Hover:TPoint;
begin
  Result:=nil; N:=SourcePreviewNode; if N=nil then Exit;
  EnsureDraft;
  Slide:=FActiveSlide;
  if FPagedEditing and FRegistry.Presentation and (FHoverPreview<>nil) then begin
    Last:=N; while Last.Children.Count>0 do Last:=TMathNode(Last.Children.Last);
    Best:=MaxInt; Hover:=FSourceHover-Point(ImageLeft,ImageTop);
    Regions:=FDraft.Regions;
    for I:=0 to High(Regions) do if (Regions[I].ID>=N.ID) and (Regions[I].ID<=Last.ID) then begin
      R:=Regions[I].Bounds;
      Distance:=Max(0,Max(R.Left-Hover.X,Hover.X-R.Right))+Max(0,Max(R.Top-Hover.Y,Hover.Y-R.Bottom));
      if Distance<Best then begin Best:=Distance; Slide:=Regions[I].Slide; end;
    end;
  end;
  if (FSourceFrameNode<>N) or (FSourceFrameSlide<>Slide) then begin
    FSourceFrameRects:=nil;
    if GeneratedTextActive then begin
      R:=GeneratedBounds; OffsetRect(R,-ImageLeft,-ImageTop);
      for Bounds in FGeneratedPreview.SelectionBounds(0,UTF8Length(FGeneratedPreview.RenderedText)) do begin
        I:=Length(FSourceFrameRects); SetLength(FSourceFrameRects,I+1);
        FSourceFrameRects[I]:=Rect(R.Left+Round(Bounds.Left*R.Width),R.Top+Round(Bounds.Top*R.Height),
          R.Left+Round(Bounds.Right*R.Width),R.Top+Round(Bounds.Bottom*R.Height));
      end;
    end else begin
      A:=N.SourceStart;
      FSourceFrameRects:=MathSelectionRects(FRoot,FDraft.FieldLookup,FDraft.Regions,A,A+MathSourceLength(N),Slide);
    end;
    if Length(FSourceFrameRects)=0 then begin
      R:=NodeBounds(N); OffsetRect(R,-ImageLeft,-ImageTop);
      if (R.Width>0) and (R.Height>0) then begin SetLength(FSourceFrameRects,1); FSourceFrameRects[0]:=R; end;
    end;
    for I:=0 to High(FSourceFrameRects) do InflateRect(FSourceFrameRects[I],3,3);
    FSourceFrameNode:=N; FSourceFrameSlide:=Slide;
  end;
  Result:=Copy(FSourceFrameRects);
  for I:=0 to High(Result) do OffsetRect(Result[I],ImageLeft,ImageTop);
end;
function TMathEditor.SourceDisclosureBounds:TRect;
var Boxes:TSelectionRects; X,Y,W:Integer;
begin
  Result:=Rect(0,0,0,0);
  if FReadOnly and not FPagedEditing then Exit;
  Boxes:=SourceFrameRects; if Length(Boxes)=0 then Exit;
  Result:=Boxes[0];
  W:=ClientWidth;
  {$IFDEF LCLgtk3}W:=Width;{$ENDIF}
  if Length(Boxes)>1 then begin
    X:=Max(0,Boxes[1].Left-28); Y:=Boxes[1].Top;
  end
  else begin
    X:=EnsureRange((Result.Left+Result.Right-28) div 2,0,Max(0,W-28));
    { Share the bottom stroke, without covering formula ink. }
    Y:=Result.Bottom-1;
  end;
  Result:=Rect(X,Y,X+28,Y+28);
end;
function TMathEditor.SourceToggleAt(X,Y:Integer; out Offset:Integer; out Formula:Boolean):Boolean;
var Toggle:TDraftSourceToggle; N:TMathNode;
begin
  if FReadOnly and not FPagedEditing then Exit(False);
  EnsureDraft; Result:=False;
  for Toggle in FDraft.SourceToggles do if FDraft.SourceControlVisible(Toggle) and
    PtInRect(Toggle.Bounds,Point(X-ImageLeft,Y-ImageTop)) then begin
    Offset:=Toggle.Offset; Formula:=Toggle.Formula; Exit(True);
  end;
  if PtInRect(SourceDisclosureBounds,Point(X,Y)) then begin
    N:=SourcePreviewNode;
    Offset:=0; if N<>nil then Offset:=N.SourceStart;
    Formula:=True; Exit(True);
  end;
end;
procedure TMathEditor.SetDocumentContext(Blocks:TStrings; Index:Integer; SharedContext:TTeXContext; const BeforeDeclarations:string; BeforeOffset:Integer);
var I:Integer; Alignment:QWord; ContextChanged:Boolean; Declarations:string;
begin
  { The document owns this stable list. Copying every block into every card
    duplicates the entire document once per paragraph. }
  if Blocks=nil then Blocks:=FOwnDocumentBlocks;
  Declarations:=BeforeDeclarations;
  if BeforeOffset<0 then begin
    BeforeOffset:=0;
    for I:=0 to Min(Index-1,Blocks.Count-1) do Inc(BeforeOffset,Length(Blocks[I]));
  end;
  if SharedContext=nil then for I:=0 to Min(Index-1,Blocks.Count-1) do
    Declarations:=Declarations+TeXContextDeclarations(Blocks[I],False,True);
  if (Declarations<>FBeforeDeclarations) or (SharedContext<>FSharedContext) then FRegistryReady:=False;
  ContextChanged:=(Blocks<>FDocumentBlocks) or (Index<>FDocumentIndex) or not FRegistryReady or (SharedContext=nil);
  if SharedContext<>nil then begin
    Alignment:=SharedContext.ParagraphAlignmentKeyAt(Length(FPreamble)+BeforeOffset);
    ContextChanged:=ContextChanged or (FSharedRevision<>SharedContext.LayoutRevision) or (Alignment<>FSharedAlignment);
    FSharedRevision:=SharedContext.LayoutRevision;
    FSharedAlignment:=Alignment;
  end;
  FDocumentBlocks:=Blocks; FDocumentIndex:=Index; FSharedContext:=SharedContext;
  FBeforeOffset:=BeforeOffset; FBeforeDeclarations:=Declarations;
  if FDraft<>nil then FDraft.ContextOffset:=Length(FPreamble)+FBeforeOffset;
  LoadRegistry;
  if ContextChanged then begin InvalidateDraft; FSelectionStyleValid:=False; end;
end;
procedure TMathEditor.SetParagraphContext(Document:TTeXDocument; Index:Integer; SharedContext:TTeXContext; const Folded:TSourceRanges);
var Offset,Before:Integer;
begin
  Offset:=Document.SourceOffset(Index,0);
  if SharedContext=nil then SetDocumentContext(Document.Blocks,Index)
  else begin
    Before:=Offset-Length(Document.Preamble);
    if SharedContext.ProjectStart>0 then Inc(Before,SharedContext.ProjectStart-Length(FPreamble));
    SetDocumentContext(Document.Blocks,Index,SharedContext,SharedContext.DeclarationsBefore(Document,Index),Before);
  end;
  SetFoldedRanges(Folded,Offset,Length(Document.Blocks[Index]));
end;
procedure TMathEditor.LoadRegistry;
var Source:string;
begin
  if FRegistryReady then Exit;
  Source:=FPreamble+LineEnding;
  if FRegistry=nil then FRegistry:=TMacroRegistry.Create;
  if FReadOnly and (FSharedContext<>nil) then
    FHeadingDeclarations:=FSharedContext.LoadPreviewRegistry(FRegistry,Source,FBeforeDeclarations,FDirectory,FEngine)
  else begin
    FRegistry.Load(Source+FBeforeDeclarations,FDirectory,FEngine);
    FHeadingDeclarations:=TeXContextDeclarations(FBeforeDeclarations);
  end;
  FRegistryReady:=True; FreeAndNil(FHintNames);
end;
function TMathEditor.PlainParagraph:Boolean;
begin
  Result:=FParagraph and not FFallback and not FCodeOnly and (FInlineSourceA<0) and
    not FFormulaSourceMode and (FSourcePreviewStart<0) and (FDefinitionSourceStart<0) and
    (FDiagramSourceStart<0) and (Length(FFoldedRanges)=0);
end;
procedure TMathEditor.ParseSource(Reflow:Boolean);
var N,Preview:TMathNode; Error:string; Serial:Integer; SourceIndex:TMathSourceIndex;
  function SourcePreviews(Node:TMathNode):TMathNode;
  var I:Integer; Child,Replacement:TMathNode; Value:string;
  begin
    Result:=Node;
    if IsSourcePreviewNode(Node) and (Node.SourceStart=FSourcePreviewStart) then begin
      Value:=Node.TeX;
      if (Node.Kind=mkFormula) or IsProseGroup(Node) then begin
        Value:=Copy(Value,Length(Node.Prefix)+1,Length(Value)-Length(Node.Prefix)-Length(Node.Suffix));
        if Node.Children.Count=0 then Node.SourcePreview:=TMathNode.Create(mkRow)
        else Node.SourcePreview:=TMathNode(Node.Children.Take(0));
        Node.Children.Clear;
      end else begin
        Result:=TMathNode.Create(mkSource); Result.SourcePreview:=Node;
      end;
      Result.SourcePreview.Parent:=nil;
      Result.Add(SourceCommand(Value,True)); Exit;
    end;
    for I:=0 to Node.Children.Count-1 do begin
      Child:=TMathNode(Node.Children[I]); Replacement:=SourcePreviews(Child);
      if Child=Replacement then Continue;
      Node.Children.Take(I); Node.ReplaceChild(I,Replacement);
    end;
  end;
  procedure SourceDiagrams(Node:TMathNode);
  var I:Integer; Preview:TMathNode; Value:string;
  begin
    if (Node.Kind=mkUnknownCommand) and not Node.SourceEditing and IsDiagramSource(Node.TeX) then begin
      if FPagedEditing then Node.SourceCollapsed:=Node.SourceStart<>FDiagramSourceStart
      else Node.SourceCollapsed:=Node.SourceStart=FCollapsedDiagramStart;
    end;
    if (FDiagramSourceStart>=0) and
       ((Node.Kind=mkDiagram) or ((Node.Kind=mkUnknownCommand) and IsDiagramSource(Node.TeX))) and
       (Node.SourceStart=FDiagramSourceStart) then begin
      Node.SourceExpanded:=True;
      if Node.Kind=mkDiagram then begin
        Value:=Node.TeX; Preview:=TMathNode.Create(mkDiagram,Node.Text);
        Preview.AdoptChildren(Node);
        Node.SourcePreview:=Preview; Node.SourceEditing:=True;
        Node.Add(SourceCommand(Value,True));
      end;
      Exit;
    end;
    for I:=0 to Node.Children.Count-1 do SourceDiagrams(TMathNode(Node.Children[I]));
  end;
  procedure Renumber(Node:TMathNode; Grouped:Boolean=False);
  var I,P:Integer; Name:string; Info:TMacroInfo;
  begin
    Node.ID:=Serial; Inc(Serial); Grouped:=Grouped or IsProseGroup(Node);
    { Declarations still affect rendering, but their invisible source is only
      a caret target after the group has been expanded. }
    if Grouped and not Node.SourceEditing and (Node.Kind in [mkCommand,mkUnknownCommand]) then begin
      Name:=Node.Text; if Node.Kind=mkUnknownCommand then Name:=Node.TeX;
      P:=1; Name:=ReadTeXCommand(Name,P); Info:=FRegistry.Find(Name);
      if IsTextStyleSwitch(Name) or ((Info<>nil) and (Info.PreviewAdapter='fontswitch')) then Node.Hidden:=True;
    end;
    { Preview trees share the layout/projection index with editable fields. }
    if Node.SourcePreview<>nil then Renumber(Node.SourcePreview,Grouped);
    for I:=0 to Node.Children.Count-1 do Renumber(TMathNode(Node.Children[I]),Grouped);
  end;
  procedure SourceDefinitions(Node:TMathNode);
  var I:Integer; D:TCommandDefinition; Field:TMathNode;
  begin
    if Node.HasDefinitionFields and
      (Node.SourceStart=FDefinitionSourceStart) and ReadCommandDefinition(Node.TeX,D) then begin
      Node.SourceExpanded:=True;
      Field:=TMathNode(Node.Children[1]); Field.Children.Clear; Field.Kind:=mkRow; Field.Text:='';
      Field.Add(SourceCommand(D.Body)); Exit;
    end;
    for I:=0 to Node.Children.Count-1 do SourceDefinitions(TMathNode(Node.Children[I]));
  end;
begin
  FreeAndNil(FCodeFields); FSelectionStyleValid:=False;
  LoadRegistry; N:=nil;
  Reflow:=Reflow and PlainParagraph and (not FDraftDirty or (FPendingEdit<>peRebuild)) and
    (FDraft<>nil) and FDraft.CanReflow(FRegistry);
  FFallback:=False;
  try
    if FCodeOnly and FDefinitionsInCode then N:=ParsePreambleCode(FSource,FRegistry)
    else if FCodeOnly then begin
      N:=TMathNode.Create(mkRow); N.Add(SourceCommand(FSource,True));
    end else if FParagraph and (FInlineSourceA>=0) then N:=ParseParagraphSource(FSource,FRegistry,FInlineSourceA,FInlineSourceB)
    else if Reflow and (FPendingEdit<>peReparse) then N:=ReparseParagraph(FSource,FDraft.SourceText,FRegistry,FRoot)
    else if FParagraph then N:=ParseParagraph(FSource,FRegistry)
    else if not ParseMath(FSource,N,Error,FRegistry,True,@ParseParagraph,nil,OuterMathMode(FDisplayMath,FEnvironment)) then
      raise Exception.Create(Error);
    if not FCodeOnly and not FParagraph then PrepareDefinitionBodies(N,FRegistry);
    if not N.MatchesSource(FSource) then raise Exception.Create('Incomplete source');
  except
    on E:Exception do
    begin
      N.Free; N:=TMathNode.Create(mkProse,FSource); N.ID:=0;
      FFallback:=True;
    end;
  end;
  if FFormulaSourceMode and not FFallback then begin
    if FParagraph then begin
      SourceIndex:=TMathSourceIndex.Create(N);
      try N:=SourcePreviews(N); finally SourceIndex.Free; end;
    end else begin
      Preview:=N; N:=TMathNode.Create(mkFormula); N.SourcePreview:=Preview;
      N.Add(SourceCommand(FSource,True));
    end;
  end;
  if (FPagedEditing or (FDiagramSourceStart>=0) or (FCollapsedDiagramStart>=0)) and not FFallback then SourceDiagrams(N);
  if (FDefinitionSourceStart>=0) and not FFallback then SourceDefinitions(N);
  FoldMathSource(N,FFoldedRanges);
  Serial:=0; Renumber(N);
  FFields.Clear; FRoot.Free; FRoot:=N; MathFields(FRoot,FFields);
  if FFields.Count=0 then FFields.Add(FRoot);
  FActive:=EnsureRange(FActive,0,FFields.Count-1);
  if Reflow and not FFallback then SourceTreeChanged(peReparse) else SourceTreeChanged(peRebuild);
end;
procedure TMathEditor.SourceTreeChanged(Edit:TParagraphEdit);
begin
  { Several keys may arrive before the next paint. Keep the most extensive edit. }
  if FDraftDirty and (FPendingEdit<Edit) then Edit:=FPendingEdit;
  FNormalizedRange.First:=-1; FCellRange.Anchor:=-1; FCellRange.Table:=nil;
  FHoverPreview:=nil;
  if FDraft<>nil then FDraft.PinnedSourceOffset:=0;
  FLinkFirst:=-1; FLinkLast:=-1; InvalidateDraft; FPendingEdit:=Edit; Invalidate;
end;
function TMathEditor.PreviewContext:TTeXContext;
var Buffer:TAnsiStringBuilder; I:Integer;
begin
  if (FSharedContext<>nil) and (FDocumentIndex>=0) and (FDocumentIndex<FDocumentBlocks.Count) and
     (FSource=FDocumentBlocks[FDocumentIndex]) then Exit(FSharedContext);
  if FContext=nil then FContext:=TTeXContext.Create;
  Result:=FContext;
  if FDocumentBlocks.Count=0 then begin Result.LoadParagraph(FPreamble,FSource,FDirectory,FEngine); Exit; end;
  Buffer:=TAnsiStringBuilder.Create(Length(FPreamble)+FBeforeOffset+Length(FSource));
  try
    Buffer.Append(FPreamble);
    for I:=0 to FDocumentBlocks.Count-1 do
      if I=FDocumentIndex then Buffer.Append(FSource) else Buffer.Append(FDocumentBlocks[I]);
    if FDocumentIndex<0 then Buffer.Append(FSource);
    Result.Load(Buffer.ToString,FDirectory,FEngine);
  finally Buffer.Free; end;
end;
procedure TMathEditor.EnsureDraft(Deadline:QWord);
var W,LayoutWidth,Points,Size,CaptionID,CaptionSpace,Tail:Integer; Scale:Double; CaptionName:string;
    LayoutCanvas:TCanvas; CaptionNode,CaptionEnvironment:TMathNode; Shapes:PTextShapeCache;
begin
  if FDraft=nil then FDraft:=TParagraphDraft.Create;
  if FRoot=nil then Exit;
  CaptionNode:=CurrentNode; Tail:=0;
  if not FReadOnly and IsEmptyMathArgument(CaptionNode) and (CaptionNode.Slot=msTrailingRow) then
    Tail:=CaptionNode.Parent.ID+1;
  if Tail<>FDraft.ActiveGridTail then begin FDraft.ActiveGridTail:=Tail; FDraftDirty:=True; end;
  W:=TextLayoutWidth;
  if not FDraftDirty and (FDraft.Context<>nil) and (FDraftPageRevision<>FDraft.Context.PageRevision) then begin
    if HasPageReferences(FSource) then FDraftDirty:=True else FDraftPageRevision:=FDraft.Context.PageRevision;
  end;
  if FDraftDirty or (FDraftWidth<>W) then
  begin
    ResetHitGeometry;
    LoadRegistry;
    Scale:=FPreviewZoom; LayoutWidth:=W; FDraft.PageDisplayScale:=0;
    if FPagedEditing and (FPageDesignWidth>0) then begin
      LayoutWidth:=FPageDesignWidth; Scale:=PageDesignScale;
      FDraft.PageDisplayScale:=FPreviewZoom/Scale;
    end;
    { Hidden previews and unrealized GTK3 editors measure on the GUI
      thread. Share one independent canvas across paragraphs and pages. }
    {$IFNDEF LCLgtk3}
    if not FReadOnly then LayoutCanvas:=Canvas else
    {$ENDIF}
    begin
      if PreviewMeasureBitmap=nil then begin PreviewMeasureBitmap:=TBitmap.Create; PreviewMeasureBitmap.SetSize(1,1); end;
      LayoutCanvas:=PreviewMeasureBitmap.Canvas; LayoutCanvas.Font.Assign(Font);
    end;
    if FTextStyleOverride<>nil then begin
      FDraft.TextStyleSeed:=FTextStyleOverride.Style; FDraft.TextColorSeed:=FTextStyleOverride.Color;
    end;
    if FDocumentPoints=0 then FDocumentPoints:=DocumentFontPoints(FPreamble);
    Points:=FDocumentPoints;
    if FDraft.TextStyleSeed.Points>0 then Points:=Max(1,Round(FDraft.TextStyleSeed.Points));
    Size:=Max(8,Round(Points*120*Scale/Max(1,LayoutCanvas.Font.PixelsPerInch)));
    FDraft.Macros:=FRegistry; FDraft.Directory:=FDirectory; FDraft.TeXEngine:=FEngine;
    FDraft.DocumentFontSize:=Points; FDraft.PreserveColors:=FPreserveColors;
    FDraft.SourceFontName:=FSourceFontName; FDraft.SourceFontPixels:=FSourceFontPixels;
    FDraft.ShowDiagramSource:=False; FDraft.ShowSourceControls:=not FReadOnly or FPagedEditing;
    FDraft.DeferSourceMap:=(FDraft.PageDisplayScale>0) or (FReadOnly and FDeferLayout);
    FDraft.OverlaySourceControls:=FPagedEditing;
    FDraft.HideEnvironmentCaptions:=FPagedEditing;
    FDraft.ColumnRoom:=FColumnRoom;
    FDraft.PageLayout:=FPagedEditing; FDraft.HideEditingMarks:=FPagedEditing;
    FDraft.DiagramSitePrefix:=IntToHex(PtrUInt(FDocumentBlocks),SizeOf(Pointer)*2);
    FDraft.HeadingContext:=FPreamble+FHeadingDeclarations;
    FDraft.Generated:=nil;
    if (FGeneratedPreview<>nil) and (FGeneratedPreview.Width>0) and (FGeneratedPreview.Source=FSource) and not FCodeOnly and not FFormulaSourceMode and (FInlineSourceA<0) then
      FDraft.Generated:=FGeneratedPreview;
    FDraft.Context:=PreviewContext;
    if not FPagedEditing then FDraft.Context.SetSourceFont(FSourceFontName,FSourceFontPixels);
    FDraft.ContextOffset:=Length(FPreamble)+FBeforeOffset;
    if FParagraph and IsGeneratedTeXBlock(FSource) and not FCodeOnly and not FFormulaSourceMode and (FInlineSourceA<0) then begin
      if FGeneratedPreview=nil then FGeneratedPreview:=TGeneratedPreview.Create(FPagedEditing and FReadOnly and FDeferLayout);
      if FGeneratedPreview.EnsureNative(LayoutCanvas,FSource,FDirectory,FDraft.Context,LayoutWidth,Size,Scale,
        Points*120*Scale/72.27,FRegistry,FEngine,nil,Deadline) then begin
        if not FGeneratedPreview.IsNative then begin FDraftDirty:=True; Exit; end;
        FDraft.Generated:=FGeneratedPreview;
      end;
    end;
    if FDraftWidth<>W then FPendingEdit:=peRebuild;
    Shapes:=nil;
    if FPagedEditing and FReadOnly and FDeferLayout then Shapes:=@FPageShapes;
    FDraft.Layout(LayoutCanvas,FRoot,LayoutWidth,FParagraph or FFallback,Size,nil,FSource,Scale,
      Points*120*Scale/72.27,FDraft.Context.ParagraphStyles(FPreamble,FHeadingDeclarations,FDirectory,FEngine),
      nil,Shapes,FPendingEdit);
    if (FDraft.NativeTitle<>nil) and (FGeneratedPreview<>nil) and IsGeneratedTeXBlock(FSource) then
      FGeneratedPreview.IndexTitle(FSource,FDraft.NativeTitle);
    if FDraft.PageDisplayScale>0 then begin
      FDraft.MeasurePageBlock(FPageMeasure);
      FDraft.ScalePage;
    end;
    FPendingEdit:=peRebuild;
    if FDraft.Context<>nil then FDraftPageRevision:=FDraft.Context.PageRevision;
    FDraftWidth:=W; FDraftDirty:=False; FCachedHeight:=Max(28,FDraft.Height+2);
    if FPagedEditing then FCachedHeight:=Max(1,FDraft.Height);
    Invalidate; { A deferred layout may keep the same height as its empty frame. }
  end;
  if FCustomPages then FDraft.PlacePageLines(FPageShifts,FPageHeight);
  CaptionID:=-1; CaptionSpace:=0; FPageCaptionPadding:=0;
  if FPagedEditing and not FReadOnly then begin
    CaptionNode:=ContainingFormula(CurrentNode);
    if CaptionNode<>nil then begin
      CaptionID:=CaptionNode.ID;
      if (FHoverPreview=CaptionNode) and not FFormulaSourceMode then FPageCaptionPadding:=30;
      CaptionSpace:=FPageCaptionPadding+Max(24,Round(24*FPreviewZoom));
      CaptionEnvironment:=EnvironmentNode('');
      if (CaptionEnvironment<>nil) and IsMathField(CaptionEnvironment) and
        (CommandContextNode(CaptionName)<>nil) and (Copy(CaptionName,1,7)<>'\begin{') then
        Inc(CaptionSpace,Max(24,Round(24*FPreviewZoom)));
    end;
  end;
  if FDraft.SetEditingSpace(CaptionID,CaptionSpace,FActiveSlide) then ResetHitGeometry;
  FCachedHeight:=Max(28,FDraft.Height+2);
  if FPagedEditing then FCachedHeight:=Max(1,FDraft.Height);
end;
procedure TMathEditor.SetPagedEditing(Value:Boolean);
begin
  if FPagedEditing=Value then Exit;
  FPagedEditing:=Value; FCustomPages:=False; FPageShifts:=nil;
  InvalidateDraft; Invalidate;
end;
procedure TMathEditor.SetPageMeasure(DesignWidth,ColumnRoom:Integer);
begin
  if (FPageDesignWidth=DesignWidth) and (FColumnRoom=ColumnRoom) then Exit;
  FPageDesignWidth:=DesignWidth; FColumnRoom:=ColumnRoom; InvalidateDraft;
end;
procedure TMathEditor.ConfigurePageLayout(const Shifts:TPageShifts; NewHeight:Integer);
begin
  if FCustomPages and (FPageHeight=NewHeight) and SamePageShifts(FPageShifts,Shifts) then Exit;
  FCustomPages:=True; FPageShifts:=Copy(Shifts); FPageHeight:=NewHeight;
  ResetHitGeometry;
  FCachedHeight:=0; Invalidate;
end;
function TMathEditor.PageLines:TPageLines;
begin EnsureDraft; Result:=FDraft.PageLines; end;
function TMathEditor.MeasurePageBlock(var Block:TPageBlock; Deadline:QWord):Boolean;
begin
  EnsureDraft(Deadline);
  Result:=(Deadline=0) or not FDraftDirty;
  if not Result then Exit;
  if FPagedEditing and (FPageDesignWidth>0) then begin
    FPageMeasure.Kind:=Block.Kind; Block:=FPageMeasure;
  end else FDraft.MeasurePageBlock(Block);
end;
function TMathEditor.NativeHeight:Integer;
begin EnsureDraft; if FPagedEditing then Result:=Max(0,FDraft.NativeHeight) else Result:=Max(28,FDraft.NativeHeight+2); end;
function TMathEditor.PageSourcesExpanded:Boolean;
begin Result:=FFormulaSourceMode or (FDiagramSourceStart>=0) or (FInlineSourceA>=0) or (FPagedEditing and FCodeOnly); end;
function TMathEditor.LoadFormula(const Source:string; out Error:string):Boolean;
begin
  FMathShortcut:=''; FVerticalRun:=False;
  FFormulaSourceMode:=False; FSourcePreviewStart:=-1; FDiagramSourceStart:=-1; FCollapsedDiagramStart:=-1; FInlineSourceA:=-1;
  FOptionalResumeOffset:=-1; FOptionalCommandStart:=-1; FOptionalTransient:=False; FOptionalBefore:='';
  FDefinitionStart:=-1;
  FDefinitionSourceStart:=-1;
  FSelectionAnchor:=-1; FSelectionFocus:=-1;
  FEmptyScriptStart:=-1;
  FParagraph:=False;
  FDocumentIndex:=-1; FDocumentBlocks:=FOwnDocumentBlocks; FOwnDocumentBlocks.Clear;
  if FBeforeDeclarations<>'' then FRegistryReady:=False;
  FSelectionStyleValid:=False; FSharedContext:=nil; FBeforeDeclarations:=''; FBeforeOffset:=0;
  FSource:=Source; FActive:=0; FSelected:=True; FCaret:=0; Error:='';
  FreeAndNil(FLocalDocument);
  ParseSource; Result:=True;
end;
procedure TMathEditor.LoadParagraph(const Source:string; Preview:TPicture; const LayoutXML:string; LayoutPage:Integer; const Positions:string);
begin
  FMathShortcut:=''; FVerticalRun:=False;
  if Source<>FSource then FVisualSourceDirty:=False;
  FEmptyScriptStart:=-1;
  if Source<>FSource then begin FOptionalResumeOffset:=-1; FOptionalCommandStart:=-1; FOptionalTransient:=False; FOptionalBefore:=''; end;
  FGeneratedAnchor:=-1; FGeneratedFocus:=0; FGeneratedHover:=-1;
  if Source<>FSource then FDefinitionStart:=-1;
  if Source<>FSource then FDefinitionSourceStart:=-1;
  if Source<>FSource then begin FInlineSourceA:=-1; FFormulaSourceMode:=False; FSourcePreviewStart:=-1; FDiagramSourceStart:=-1; FCollapsedDiagramStart:=-1; end;
  if FCommandHints<>nil then FCommandHints.Visible:=False;
  FSelectionAnchor:=-1; FSelectionFocus:=-1;
  FParagraph:=True; FSource:=Source; FActive:=0; FSelected:=False; FCaret:=0; FActiveSlide:=0;
  FreeAndNil(FLocalDocument); ParseSource;
end;
procedure TMathEditor.SetGeneratedPreview(Image:TPreviewImage; const LayoutXML:string; LayoutPage:Integer);
begin
  if IsGeneratedTeXBlock(FSource) and (Pos('\maketitle',FSource)=0) then begin
    { Contents and bibliography never acquire a compiled image or PDF layout. }
    EnsureDraft; Exit;
  end;
  if not IsGeneratedTeXBlock(FSource) or (Image=nil) or (Image.PreviewWidth<1) then begin
    if FGeneratedPreview<>nil then begin
      FreeAndNil(FDraft);
      FreeAndNil(FGeneratedPreview); InvalidateDraft;
    end;
    Exit;
  end;
  if FGeneratedPreview=nil then FGeneratedPreview:=TGeneratedPreview.Create;
  FGeneratedPreview.Load(Image,FSource,FSharedContext,LayoutXML,LayoutPage); InvalidateDraft;
end;
procedure TMathEditor.ClickPreview(X,Y,PreviewWidth,PreviewHeight:Integer);
begin EnsureDraft; HitField(X,Y); end;
function TMathEditor.InMath:Boolean;
begin Result:=not FFallback and (not FParagraph or IsMathField(CurrentNode)); end;
procedure TMathEditor.MovePastNode(Node:TMathNode);
var N,P:TMathNode; I,Offset,A,B,Distance,BestDistance:Integer; SourceIndex:TMathSourceIndex;
begin
  SourceIndex:=TMathSourceIndex.Create(FRoot);
  try
  Offset:=Node.SourceStart+MathSourceLength(Node);
  BestDistance:=MaxInt;
  for I:=0 to FFields.Count-1 do begin
    N:=TMathNode(FFields[I]); P:=N;
    while (P<>nil) and (P<>Node) do P:=P.Parent;
    if P<>nil then Continue;
    A:=MathSourceOffset(N); B:=A+Length(N.Text); if B<Offset then Continue;
    Distance:=Max(A-Offset,0);
    if Distance<BestDistance then begin
      BestDistance:=Distance; FActive:=I; FCaret:=FieldCharOffset(N.Text,Offset-A);
      if Distance=0 then Break;
    end;
  end;
  finally SourceIndex.Free; end;
  if BestDistance=MaxInt then SetSourceCaret(Offset);
  FSelected:=False; FSelectionAnchor:=-1; FSelectionFocus:=-1;
  NotifySelection; Invalidate;
end;
function TMathEditor.InTextArgument:Boolean;
var N:TMathNode;
begin
  N:=CurrentNode;
  while N<>nil do
  begin
    if N.Kind=mkFormula then Exit(False);
    if N.TextMode or ((N.Kind=mkCommand) and (N.Text='\text')) then Exit(True);
    N:=N.Parent;
  end;
  Result:=False;
end;
function TMathEditor.LeaveFormula:Boolean;
var N:TMathNode; Finish:Integer;
begin
  Result:=False;
  N:=CurrentNode;
  while (N<>nil) and not (N.Kind in [mkGroup,mkOptional,mkFormula]) do N:=N.Parent;
  if (N<>nil) and (N.Kind=mkFormula) then begin
    Finish:=N.SourceStart+MathSourceLength(N)-Length(N.Suffix);
    if Trim(Copy(FSource,SourceCaret+1,Max(0,Finish-SourceCaret)))='' then begin MovePastNode(N); Exit(True); end;
  end;
end;
function TMathEditor.MathSpace:Boolean;
var N,Container:TMathNode;
begin
  Result:=False; if not InMath or InTextArgument then Exit;
  if LeaveFormula then Exit(True);
  Result:=True; N:=CurrentNode;
  while N<>nil do begin
    Container:=N.Parent;
    if N.Kind in [mkGroup,mkOptional] then begin
      if (N.Prefix<>'') and (N.Prefix[1] in ['^','_']) then begin MovePastNode(N); Exit; end;
      if (Container<>nil) and (Container.Kind in [mkCommand,mkFraction,mkRoot,mkIndexedRoot,mkAccent,mkBinomial]) then
        MovePastNode(Container)
      else MovePastNode(N);
      Exit;
    end;
    if N.Kind in [mkCommand,mkFraction,mkRoot,mkIndexedRoot,mkAccent,mkBinomial] then begin MovePastNode(N); Exit; end;
    if N.Kind=mkFormula then Break;
    N:=Container;
  end;
  MoveHorizontal(1); Invalidate;
end;
function TMathEditor.InsertScript(const Value:string):Boolean;
var N,Script:TMathNode; Offset,EndOffset:Integer; S:string;
begin
  Result:=InMath and not InTextArgument and ((Value='^') or (Value='_'));
  if not Result then Exit;
  N:=CurrentNode; if N=nil then Exit;
  if FSelected then begin FSelected:=False; FCaret:=UTF8Length(N.Text); end;
  Offset:=SourceCaret; Script:=N;
  while Script<>nil do
  begin
    if (Script.Kind=mkGroup) and (Script.Prefix<>'') and (Script.Prefix[1] in ['^','_']) then Break;
    Script:=Script.Parent;
  end;
  if Script<>nil then
  begin
    EndOffset:=Script.SourceStart+MathSourceLength(Script);
    S:=Trim(Copy(FSource,Offset+1,EndOffset-Offset));
    while (S<>'') and (S[1]='}') do Delete(S,1,1);
    if (S='') and (Script.Prefix[1]<>Value[1]) then Offset:=EndOffset;
  end;
  Commit(Copy(FSource,1,Offset)+Value+'{}'+Copy(FSource,Offset+1,MaxInt),Offset+2);
end;
function TMathEditor.DeleteEmptyFormula:Boolean;
var N:TMathNode; Start,Finish:Integer;
begin
  Result:=False; N:=CurrentNode;
  N:=ContainingFormula(N);
  if (N=nil) or (N.Children.Count=0) or (Trim(TMathNode(N.Children[0]).TeX)<>'') then Exit;
  Start:=N.SourceStart; Finish:=Start+MathSourceLength(N);
  Commit(ReplaceSourceRange(FSource,Start,Finish),Start); Result:=True;
end;
function TMathEditor.DeleteStructure:Boolean;
var N,Argument,Command,EndingGroup,Field:TMathNode; Start,Finish,Position,I:Integer; Keep,Prefix,Rest,Value:string; SourceIndex:TMathSourceIndex;
    OpeningBrace:Boolean;
  function NeedsSpace(const Left,Right:string):Boolean;
  var P:Integer;
  begin
    Result:=False;
    if (Right='') or not (Right[1] in ['a'..'z','A'..'Z','@']) then Exit;
    P:=Length(Left); while (P>0) and (Left[P] in ['a'..'z','A'..'Z','@']) do Dec(P);
    Result:=(P>0) and (P<Length(Left)) and (Left[P]='\');
  end;
  procedure FindEnding(Node:TMathNode);
  var I,L:Integer; P:TMathNode;
  begin
    L:=Node.SourceStart;
    if IsStandaloneMathGroup(Node) and (Node.Prefix='{') and (MathSourceOffset(Node)=Position) then begin
      EndingGroup:=Node; OpeningBrace:=True;
    end;
    if (IsStandaloneMathGroup(Node) or IsDelimiterGroup(Node)) and
       not OpeningBrace and ((L+MathSourceLength(Node)=Position) or (L=Position)) then
    begin
      P:=N; while (P<>nil) and (P<>Node) do P:=P.Parent;
      if P=nil then EndingGroup:=Node;
    end;
    for I:=0 to Node.Children.Count-1 do FindEnding(TMathNode(Node.Children[I]));
  end;
begin
  Result:=False; N:=CurrentNode; if (N=nil) or IsVerbatimField(N) then Exit;
  Command:=N.Parent;
  while Command<>nil do begin
    if (Command.Kind=mkGroup) and (Command.Prefix<>'') and (Command.Prefix[1] in ['^','_']) and
       (Command.Children.Count=1) and (SourceCaret=MathSourceOffset(TMathNode(Command.Children[0]))) then begin
      Argument:=TMathNode(Command.Children[0]); Keep:=Argument.TeX;
      if (Argument.Kind=mkGroup) and (Argument.Prefix='{') then
        Keep:=Copy(Keep,2,Length(Keep)-1-Length(Argument.Suffix));
      Start:=Command.SourceStart; Finish:=Start+MathSourceLength(Command);
      Prefix:=Copy(FSource,1,Start); Rest:=Copy(FSource,Finish+1,MaxInt);
      if NeedsSpace(Prefix,Keep+Rest) then Prefix:=Prefix+' ';
      Position:=Length(Prefix); Value:=Prefix+Keep;
      if NeedsSpace(Value,Rest) then Value:=Value+' ';
      Commit(Value+Rest,Position); Exit(True);
    end;
    Command:=Command.Parent;
  end;
  Position:=SourceCaret; Argument:=N; EndingGroup:=nil; OpeningBrace:=False;
  { A literal immediately to the left takes precedence over a delimiter
    beginning here. This includes the insertion slot after a unary minus. }
  SourceIndex:=TMathSourceIndex.Create(FRoot);
  try
    for I:=0 to FFields.Count-1 do begin
      Field:=TMathNode(FFields[I]);
      if (Field.Kind in [mkText,mkProse]) and (Field.Text<>'') and
         (MathSourceOffset(Field)+Length(Field.Text)=Position) then Exit;
    end;
    FindEnding(FRoot);
  finally SourceIndex.Free; end;
  if EndingGroup<>nil then
  begin
    Start:=EndingGroup.SourceStart; Finish:=Start+MathSourceLength(EndingGroup);
    Keep:=EndingGroup.BodySource(FSource);
   Commit(ReplaceSourceRange(FSource,Start,Finish,Keep),Start+IfThen(OpeningBrace or (Position=Start),0,Length(Keep))); Exit(True);
  end;
  while (Argument<>nil) and (Argument.Parent<>nil) do
  begin
    Command:=Argument.Parent;
    if (IsStandaloneMathGroup(Command) or IsDelimiterGroup(Command)) and
       (Position=MathSourceOffset(Command)) then
    begin
      Start:=Command.SourceStart;
      Keep:=Command.BodySource(FSource);
      Finish:=Start+MathSourceLength(Command);
    Commit(ReplaceSourceRange(FSource,Start,Finish,Keep),Start); Exit(True);
    end;
    if (Command.Kind=mkCommand) and (Position=MathSourceOffset(Argument)) then
    begin
      Start:=Command.SourceStart; Finish:=Start+MathSourceLength(Command);
      Keep:=Argument.TeX;
      if Argument.Kind in [mkGroup,mkOptional] then
        Keep:=Copy(Keep,Length(Argument.Prefix)+1,Length(Keep)-Length(Argument.Prefix)-Length(Argument.Suffix));
    Commit(ReplaceSourceRange(FSource,Start,Finish,Keep),Start); Exit(True);
    end;
    Argument:=Argument.Parent;
  end;
end;
function TMathEditor.SelectPreviousCommand:Boolean;
var Position,First:Integer; Index:TMathSourceIndex;
  procedure Find(Node:TMathNode);
  var I,A,B:Integer;
  begin
    A:=Node.SourceStart; B:=A+MathSourceLength(Node);
    if (Position<A) or (Position>B) then Exit;
    if (B=Position) and (A<Position) and ((Node.Kind in [mkCommand,mkTextCommand,mkUnknownCommand,mkDefinition]) or
      ((Node.Kind=mkGroup) and (Copy(Node.Prefix,1,1)='\'))) then
      First:=Min(First,A);
    for I:=0 to Node.Children.Count-1 do Find(TMathNode(Node.Children[I]));
  end;
begin
  Result:=False;
  if FCodeOnly or IsCodeField(CurrentNode) or IsVerbatimField(CurrentNode) then Exit;
  Position:=SourceCaret; First:=Position; Index:=TMathSourceIndex.Create(FRoot);
  try Find(FRoot); finally Index.Free; end;
  Result:=First<Position; if Result then SetSourceSelection(First,Position);
end;
function TMathEditor.DeletePreviousMacro:Boolean;
var I,Position,Start,Finish:Integer; N:TMathNode; SourceIndex:TMathSourceIndex;
begin
  Result:=False; if IsVerbatimField(CurrentNode) then Exit; Position:=SourceCaret;
  SourceIndex:=TMathSourceIndex.Create(FRoot);
  try
  for I:=FFields.Count-1 downto 0 do
  begin
    N:=TMathNode(FFields[I]);
    if (N.Parent<>nil) and (N.Parent.Kind in [mkDefinition,mkUnknownCommand]) then begin
      if N=CurrentNode then Continue;
      N:=N.Parent;
    end else if not (N.Kind in [mkCommand,mkTextCommand]) or (N.Children.Count<>0) then Continue;
    Start:=N.SourceStart; Finish:=Start+MathSourceLength(N);
    if (Finish>Position) or (Trim(Copy(FSource,Finish+1,Position-Finish))<>'') then Continue;
    if (N=CurrentNode) and (FCaret<>0) then Continue;
    Result:=True; Break;
  end;
  finally SourceIndex.Free; end;
  if not Result then Exit;
  while (Position<Length(FSource)) and (FSource[Position+1] in [' ',#9]) do Inc(Position);
  Commit(ReplaceSourceRange(FSource,Start,Position),Start);
end;
function TMathEditor.DeleteVerbatim(Key:Word):Boolean;
var Node,Verbatim:TMathNode; Position,Start,ContentStart,ContentEnd,Finish,A,B:Integer;
  procedure Find(N:TMathNode);
  var I,L,R:Integer;
  begin
    if InlineLiteralGroup(N) then begin
      L:=N.SourceStart; R:=L+MathSourceLength(N);
      if ((Position>L) and (Position<R)) or ((Key=VK_BACK) and (Position=R)) or
        ((Key=VK_DELETE) and (Position=L)) then Verbatim:=N;
    end;
    for I:=0 to N.Children.Count-1 do Find(TMathNode(N.Children[I]));
  end;
begin
  Result:=False; Position:=SourceCaret;
  if IsVerbatimField(CurrentNode) then begin
    Start:=Position; if Key=VK_BACK then Dec(Start,2);
    if (Start>=0) and (Copy(FSource,Start+1,2)=#13#10) then begin
      Commit(Copy(FSource,1,Start)+Copy(FSource,Start+3,MaxInt),Start); Exit(True);
    end;
  end;
  Verbatim:=nil; Find(FRoot);
  if Verbatim=nil then Exit;
  Start:=Verbatim.SourceStart;
  Finish:=Start+MathSourceLength(Verbatim); ContentStart:=MathSourceOffset(Verbatim);
  ContentEnd:=Finish-Length(Verbatim.Suffix);
  if (ContentStart=ContentEnd) or ((Key=VK_BACK) and (Position<=ContentStart)) or
     ((Key=VK_DELETE) and (Position>=ContentEnd)) then begin
   Commit(Copy(FSource,1,Start)+Copy(FSource,ContentStart+1,ContentEnd-ContentStart)+
      Copy(FSource,Finish+1,MaxInt),Start+EnsureRange(Position-ContentStart,0,ContentEnd-ContentStart));
    Exit(True);
  end;
  Node:=TMathNode(Verbatim.Children[0]); Position:=EnsureRange(Position,ContentStart,ContentEnd);
  A:=UTF8Length(Copy(FSource,ContentStart+1,Position-ContentStart)); B:=A;
  if Key=VK_BACK then Dec(A) else Inc(B);
  A:=ContentStart+FieldByteOffset(Node.Text,A);
  B:=ContentStart+FieldByteOffset(Node.Text,B);
  Commit(ReplaceSourceRange(FSource,A,B),A); Result:=True;
end;
function TMathEditor.Formula:string;
begin Result:=FSource; end;
function TMathEditor.CurrentNode:TMathNode;
begin Result:=nil; if (FActive>=0) and (FActive<FFields.Count) then Result:=TMathNode(FFields[FActive]); end;
function TMathEditor.GetReady:Boolean;
begin EnsureDraft; Result:=FRoot<>nil; end;
function TMathEditor.GetLayoutPending:Boolean;
begin Result:=FDraftDirty or (FDraft=nil) or (FCachedHeight=0) or (FDraftWidth<>TextLayoutWidth); end;
function TMathEditor.TextLayoutWidth:Integer;
begin
  if FTextAreaWidth>0 then Exit(FTextAreaWidth);
  {$IFDEF LCLgtk3}Result:=Max(1,Width);{$ELSE}Result:=Max(1,ClientWidth);{$ENDIF}
end;
procedure TMathEditor.SetTextAreaWidth(Value:Integer);
begin if Value=FTextAreaWidth then Exit; FTextAreaWidth:=Max(0,Value); InvalidateDraft; end;
function TMathEditor.GetMarginLeft:Integer;
var R:TRect;
begin
  Result:=0;
  { The card is moved left by this gutter, so body text keeps its page position. }
  if FParagraph and (FTextAreaWidth>0) and (not FReadOnly or FPagedEditing) then Result:=32;
  if FDraft=nil then Exit; R:=FDraft.MarginBounds; if R.Left<0 then Result:=Max(Result,2-R.Left);
end;
function TMathEditor.MarginNoteBounds:TRect;
begin
  Result:=Rect(0,0,0,0); if FDraft=nil then Exit;
  Result:=FDraft.MarginBounds; OffsetRect(Result,ImageLeft,ImageTop);
end;
function TMathEditor.GetPreferredWidth:Integer;
var R:TRect;
begin
  Result:=TextLayoutWidth+GetMarginLeft; if FDraft=nil then Exit;
  R:=MarginNoteBounds; if not R.IsEmpty then Result:=Max(Result,R.Right+2);
end;
function TMathEditor.GetPreferredHeight:Integer;
var R:TRect; Toggle:TDraftSourceToggle; Note:TPageCaption;
begin
  if (FCachedHeight=0) or (FDraftWidth<>TextLayoutWidth) then EnsureDraft;
  Result:=Max(28,FCachedHeight);
  if FPagedEditing then Result:=Max(1,FCachedHeight);
  if not FReadOnly and not FCustomPages then Inc(Result,12); { Room for the current command's name. }
  R:=SourceDisclosureBounds;
  if R.Width>0 then Result:=Max(Result,R.Bottom+2);
  R:=MarginNoteBounds; if not R.IsEmpty then Result:=Max(Result,R.Bottom+2);
  if FPagedEditing and not FReadOnly then for Note in PageCaptions do
    if Note.Line<0 then Result:=Max(Result,Note.Bounds.Top+Note.Space);
  if FPagedEditing and (FDraft<>nil) then for Toggle in FDraft.SourceToggles do
    if FDraft.SourceControlVisible(Toggle) then Result:=Max(Result,Toggle.Bounds.Bottom+ImageTop+2);
end;
{$I matheditorgenerated.inc}
procedure TMathEditor.SetPreviewZoom(Value:Double);
begin
  { Paper dimensions and the viewport already determine the page scale. }
  if (FPageDesignWidth=0) or (Value<=0) then Value:=EnsureRange(Value,0.1,8.0);
  if Value=FPreviewZoom then Exit;
  FPreviewZoom:=Value; InvalidateDraft; Invalidate;
end;
function TMathEditor.ImageTop:Integer;
begin if FParagraph then Result:=-FPaintOffset.Y else Result:=34; end;
function TMathEditor.ImageLeft:Integer;
begin if FParagraph then Result:=GetMarginLeft-FPaintOffset.X else Result:=8; end;
function TMathEditor.DisplayBounds(Index:Integer):TRect;
begin Result:=FieldBounds(Index); OffsetRect(Result,ImageLeft,ImageTop); end;
function TMathEditor.ActiveRegions:TDraftRegions;
var I,J,First:Integer; N:TMathNode; Regions:TDraftRegions;
begin
  Result:=nil; J:=0;
  EnsureDraft; Regions:=FDraft.Regions;
  N:=CurrentNode;
  while N<>nil do
  begin
    if FRegistry.Presentation then begin
      First:=-1;
      for I:=0 to High(Regions) do if Regions[I].ID=N.ID then begin
        if First<0 then First:=I;
        if (Regions[I].Slide=FActiveSlide) or (Regions[I].Slide=0) then begin First:=I; Break; end;
      end;
      if First>=0 then FActiveSlide:=Regions[First].Slide;
    end;
    for I:=0 to High(Regions) do
      if (Regions[I].ID=N.ID) and ((Regions[I].Slide=0) or (Regions[I].Slide=FActiveSlide)) then
      begin
        if J=Length(Result) then SetLength(Result,Max(4,J*2));
        Result[J]:=Regions[I]; OffsetRect(Result[J].Bounds,ImageLeft,ImageTop); Inc(J);
      end;
    if J>0 then begin SetLength(Result,J); Exit; end;
    N:=N.Parent;
  end;
end;
function TMathEditor.FieldBounds(Index:Integer):TRect;
var N:TMathNode; Region:TDraftRegion;
begin
  EnsureDraft; Result:=Rect(10,10,30,34);
  if (Index<0) or (Index>=FFields.Count) then Exit;
  N:=TMathNode(FFields[Index]);
  for Region in FDraft.Regions do if (Region.ID=N.ID) and
    ((FActiveSlide=0) or (Region.Slide=0) or (Region.Slide=FActiveSlide)) then begin
    Result:=Region.Bounds;
    if (Index<>FActive) or ((FCaret>=Region.FirstChar) and (FCaret<=Region.FirstChar+Region.CharCount)) then Exit;
  end;
end;
procedure TMathEditor.WMGetDlgCode(var Message:TLMGetDlgCode);
begin Message.Result:=DLGC_WANTARROWS or DLGC_WANTCHARS or DLGC_WANTTAB; end;
procedure TMathEditor.ClearLinkHover;
begin
  if FGeneratedHover>=0 then begin FGeneratedHover:=-1; Cursor:=crIBeam; Invalidate; end;
  if FLinkFirst<0 then Exit;
  FLinkFirst:=-1; FLinkLast:=-1; Cursor:=crIBeam; Invalidate;
end;
procedure TMathEditor.CMMouseLeave(var Message:TLMessage);
var HadHover:Boolean;
begin
  if csDestroying in ComponentState then begin inherited; Exit; end;
  HadHover:=FPagedEditing and PageHovering;
  FHoverPreview:=nil; FSourceHover:=Point(-1,-1);
  if FDraft<>nil then begin FDraft.SourceHover:=FSourceHover; FDraft.PinnedSourceOffset:=0; end;
  Invalidate;
  FLinkTimer.Enabled:=False; ClearLinkHover; inherited;
  if HadHover and Assigned(FLayout) then FLayout(Self);
end;
procedure TMathEditor.UpdateSourceHover(X,Y:Integer);
var Previous,Node:TMathNode; R,B:TRect; Old,OldDraft,Position:TPoint; OldPin,Pin:Integer;
    RepaintNeeded,WasVisible,ButtonHit:Boolean; Toggle:TDraftSourceToggle;
begin
  { Native mouse notifications can arrive after an offscreen cache was freed,
    or before a newly visible paragraph has received its first paint. }
  if (FDraft=nil) or (FReadOnly and not FPagedEditing) then begin FSourceHover:=Point(X,Y); FHoverPreview:=nil; Exit; end;
  Previous:=FHoverPreview; R:=Rect(0,0,0,0); B:=R; Old:=FSourceHover; OldDraft:=FDraft.SourceHover;
  Node:=SourcePreviewNode;
  if Node<>nil then begin R:=NodeBounds(Node); InflateRect(R,3,3); B:=SourceDisclosureBounds; end;
  EnsureDraft;
  Position:=Point(X-ImageLeft,Y-ImageTop); OldPin:=FDraft.PinnedSourceOffset; Pin:=0;
  { Test the already visible controls before looking through them at the next
    line. A button owns hover and clicks until the pointer leaves its bounds. }
  ButtonHit:=False;
  for Toggle in FDraft.SourceToggles do if FDraft.SourceControlVisible(Toggle) and PtInRect(Toggle.Bounds,Position) then begin
    Pin:=Toggle.Offset+1; ButtonHit:=True; Break;
  end;
  if not ButtonHit and PtInRect(B,Point(X,Y)) then begin ButtonHit:=True; Pin:=-1; end;
  FSourceHover:=Point(X,Y); FDraft.SourceHover:=Position; FDraft.PinnedSourceOffset:=Pin;
  if FDragging then Exit;
  if Pin>0 then FHoverPreview:=nil
  else if not ButtonHit then begin
    Node:=FDraft.SourcePreviewAt(FDraft.SourceHover);
    { The orange definition's body already owns a disclosure control. Its
      header still exposes the whole command; a nested formula owns its own
      hover outline. Never paint both controls over the same contents. }
    if (Node<>nil) and (Node.Kind=mkDefinition) then
      for Toggle in FDraft.SourceToggles do
        if (Toggle.Offset=Node.SourceStart) and not Toggle.Formula and
          PtInRect(Toggle.PreviewBounds,Position) then begin Node:=nil; FHoverPreview:=nil; Break; end;
    if (Node<>nil) or not PtInRect(R,FSourceHover) then FHoverPreview:=Node;
    if FHoverPreview<>nil then begin Pin:=-1; FDraft.PinnedSourceOffset:=Pin; end;
  end;
  RepaintNeeded:=(FHoverPreview<>Previous) or (OldPin<>Pin) or
    ((PtInRect(R,Old) or PtInRect(B,Old))<>(PtInRect(R,FSourceHover) or PtInRect(B,FSourceHover)));
  for Toggle in FDraft.SourceToggles do begin
    WasVisible:=Toggle.Expanded or (OldPin=Toggle.Offset+1) or
      ((OldPin=0) and (PtInRect(Toggle.PreviewBounds,OldDraft) or PtInRect(Toggle.Bounds,OldDraft)));
    RepaintNeeded:=RepaintNeeded or (WasVisible<>FDraft.SourceControlVisible(Toggle));
  end;
  if Assigned(FLayout) and ((FPagedEditing and RepaintNeeded) or
    ((FHoverPreview<>Previous) and (FHoverPreview<>nil) and (PreferredHeight>Height))) then FLayout(Self);
  if RepaintNeeded then Invalidate;
  { The layout callback can evict this offscreen editor's render cache. }
  if FPagedEditing and (FHoverPreview<>nil) and (FRegistry<>nil) and
    FRegistry.Presentation and (Old<>FSourceHover) then Invalidate;
end;
procedure TMathEditor.UpdateLinkHover(CtrlPressed:Boolean);
var Region:TDraftRegion; K,Offset,First,Last:Integer; N:TMathNode; Target:string; P:TPoint;
begin
  if not CtrlPressed then begin ClearLinkHover; Exit; end;
  EnsureDraft;
  if GeneratedTextActive then begin
    FGeneratedHover:=GeneratedLinkAt(FLinkMouse.X,FLinkMouse.Y);
    if FGeneratedHover>=0 then Cursor:=crHandPoint else Cursor:=crIBeam;
    Invalidate; Exit;
  end;
  P:=Point(FLinkMouse.X-ImageLeft,FLinkMouse.Y-ImageTop); Offset:=-1;
  for Region in FDraft.Regions do begin
    if not PtInRect(Region.Bounds,P) then Continue;
    N:=FDraft.FieldLookup.Find(Region.ID); if N=nil then Continue;
    K:=Region.FirstChar+NearestTextStop(Region,P.X,P.Y);
    Offset:=MathSourceOffset(N)+FieldByteOffset(N.Text,K); Break;
  end;
  if not LinkedTeXInputRange(FSource,Offset,First,Last) and
     not TeXHyperlinkAt(FSource,Offset,Target,First,Last) then begin ClearLinkHover; Exit; end;
  if (First=FLinkFirst) and (Last=FLinkLast) then Exit;
  FLinkFirst:=First; FLinkLast:=Last; Cursor:=crHandPoint; Invalidate;
end;
procedure TMathEditor.LinkTimer(Sender:TObject);
begin
  FLinkMouse:=ScreenToClient(Mouse.CursorPos);
  if not Application.Active or not IsVisible or not PtInRect(ClientRect,FLinkMouse) then begin
    FLinkTimer.Enabled:=False; ClearLinkHover; Exit;
  end;
  UpdateLinkHover(ssCtrl in GetKeyShiftState);
end;
procedure TMathEditor.KeyUp(var Key:Word; Shift:TShiftState);
begin if Key=VK_CONTROL then ClearLinkHover; inherited KeyUp(Key,Shift); end;
function TMathEditor.LinkUnderlineRects:TSelectionRects;
var R:TRect; Bounds:TVectorImageBounds;
begin
  Result:=nil;
  if GeneratedTextActive and (FGeneratedHover>=0) and (FGeneratedHover<Length(FGeneratedPreview.Links)) then begin
    R:=GeneratedBounds; Bounds:=FGeneratedPreview.Links[FGeneratedHover].Bounds; SetLength(Result,1);
    Result[0]:=Rect(R.Left+Round(Bounds.Left*R.Width),R.Top+Round(Bounds.Top*R.Height),
      R.Left+Round(Bounds.Right*R.Width),R.Top+Round(Bounds.Bottom*R.Height)); Exit;
  end;
  if FLinkFirst<0 then Exit;
  Result:=ScreenSelection(FLinkFirst,FLinkLast,0);
end;
function TMathEditor.ScreenSelection(A,B,Slide:Integer):TSelectionRects;
var I,X,Y:Integer;
begin
  EnsureDraft;
  Result:=MathSelectionRects(FRoot,FDraft.FieldLookup,FDraft.Regions,A,B,Slide);
  X:=ImageLeft; Y:=ImageTop;
  for I:=0 to High(Result) do OffsetRect(Result[I],X,Y);
end;
procedure TMathEditor.NormalizeSelection(var A,B:Integer);
begin
  if (FInlineSourceA>=0) and (A>=FInlineSourceA) and (B<=FInlineSourceB) then Exit;
  if FCodeOnly and not (FDefinitionsInCode and EditingDefinition) then Exit;
  if (A=FNormalizedRange.First) and (B=FNormalizedRange.After) then begin
    A:=FNormalizedRange.Left; B:=FNormalizedRange.Right; Exit;
  end;
  FNormalizedRange.First:=A; FNormalizedRange.After:=B;
  NormalizeMathSelection(FRoot,A,B,FSource);
  FNormalizedRange.Left:=A; FNormalizedRange.Right:=B;
end;
function TMathEditor.SelectionRange(out A,B:Integer):Boolean;
var Ranges:TSourceRanges;
begin
  A:=FSelectionFocus; if A<0 then A:=SourceCaret; B:=A;
  Result:=(FSelectionAnchor>=0) and (FSelectionAnchor<>A);
  if Result then begin
    B:=Max(A,FSelectionAnchor); A:=Min(A,FSelectionAnchor);
    if SelectingTableCells then begin
      Ranges:=SelectedSourceRanges;
      if Length(Ranges)>0 then begin A:=Ranges[0].Start; B:=Ranges[High(Ranges)].Finish; Exit; end;
    end;
    NormalizeSelection(A,B);
  end;
end;
function TMathEditor.SelectedRects:TSelectionRects;
var A,B:Integer;
begin
  if GeneratedTextActive then Exit(GeneratedRects);
  Result:=nil; if not SelectionRange(A,B) then Exit;
  Result:=ScreenSelection(A,B,FActiveSlide);
end;
procedure TMathEditor.PaintSelection;
begin DrawSelectionOutline(Canvas,SelectedRects); end;
procedure TMathEditor.SetSourceSelection(Anchor,Focus:Integer);
var Notify:TNotifyEvent;
begin
  Anchor:=EnsureRange(Anchor,0,Length(FSource)); Focus:=EnsureRange(Focus,0,Length(FSource));
  if not FSelected and (FSelectionAnchor=Anchor) and (FSelectionFocus=Focus) and (SourceCaret=Focus) then Exit;
  Notify:=FSelectionChange; FSelectionChange:=nil;
  try if SourceCaret<>Focus then SetSourceCaret(Focus);
  finally FSelectionChange:=Notify; end;
  FSelectionAnchor:=Anchor; FSelectionFocus:=Focus; FSelected:=False; Invalidate;
  NotifySelection;
end;
procedure TMathEditor.ClearSourceSelection;
begin
  if not FSelected and (FSelectionAnchor<0) and (FSelectionFocus<0) then Exit;
  FSelectionAnchor:=-1; FSelectionFocus:=-1; FSelected:=False;
  Invalidate; NotifySelection;
end;
function TMathEditor.HitOffset(X,Y:Integer):Integer;
begin
  ClickPreview(X-ImageLeft,Y-ImageTop,ClientWidth,ClientHeight);
  Result:=SourceCaret;
end;
function TMathEditor.CaretPoint:TPoint;
var R:TDraftRegions; J:Integer; Bounds:TRect; Optional:TMathNode;
begin
  if GeneratedTextActive then begin Bounds:=GeneratedCaretBounds; Exit(Point(Bounds.Left,(Bounds.Top+Bounds.Bottom) div 2)); end;
  Optional:=MissingOptionalArgument(CurrentNode);
  if (Optional<>nil) and (SourceCaret=FOptionalResumeOffset) then begin
    Bounds:=NodeBounds(Optional);
    Exit(Point(Bounds.Left+Round(Double(Bounds.Width)*FOptionalResumeCaret/Max(1,Length(Optional.Text))),
      (Bounds.Top+Bounds.Bottom) div 2));
  end;
  R:=ActiveRegions; Result:=Point(10,10); J:=CaretRegion(R);
  if J<0 then Exit;
  Result:=R[J].CaretPoint(FCaret-R[J].FirstChar);
end;
function TMathEditor.CaretRegion(const Regions:TDraftRegions):Integer;
var I:Integer; AtParagraphEnd,Units:Boolean;
begin
  Result:=-1;
  Units:=NativeUnitField;
  AtParagraphEnd:=FParagraph and not IsCodeField(CurrentNode) and (SourceCaret=Length(TrimRight(FSource)));
  for I:=0 to High(Regions) do
    if (FCaret>=Regions[I].FirstChar) and (FCaret<=Regions[I].FirstChar+Regions[I].CharCount) then begin
      { At the final visible stop, prefer the text's ink rectangle over the
        following zero-width separator's font rectangle. }
      if AtParagraphEnd and (Result>=0) and (Regions[I].FirstChar=FCaret) and
        (FCaret>Regions[Result].FirstChar) then Continue;
      if Units and (Result>=0) and (Regions[I].FirstChar=FCaret) and
        (FCaret>Regions[Result].FirstChar) then Continue;
      Result:=I;
    end;
  if (Result<0) and (Length(Regions)>0) then Result:=High(Regions);
end;
procedure TMathEditor.BeginSelectionAt(X,Y:Integer; Shift:TShiftState);
begin MouseDown(mbLeft,Shift,X,Y); end;
procedure TMathEditor.BeginSelectionAtSource(Offset:Integer; Shift:TShiftState);
var Anchor:Integer; P:TPoint;
begin
  Anchor:=FSelectionAnchor; if Anchor<0 then Anchor:=SourceCaret;
  FDragging:=True; FMouseMoved:=False; FVerticalRun:=False; FLinkClick:=False;
  SetSourceCaret(Offset); P:=CaretPoint; FDragPoint:=P;
  if ssShift in Shift then FSelectionAnchor:=Anchor else FSelectionAnchor:=SourceCaret;
  MouseCapture:=True;
  if Assigned(FDocumentGesture) then FDocumentGesture(Self,ClientToScreen(P),0,Shift);
end;
procedure TMathEditor.CancelSelectionDrag;
begin
  FDragging:=False;
  if MouseCapture then MouseCapture:=False;
end;
function TMathEditor.NodeBounds(Node:TMathNode):TRect;
var Last:TMathNode; Region:TDraftRegion; Have:Boolean; R:TRect;
begin
  Result:=Rect(0,0,0,0); if Node=nil then Exit;
  EnsureDraft; Have:=False; Last:=Node;
  { ParseSource numbers the tree in preorder. A subtree is one contiguous
    ID range, so painting need not scan every region once per descendant. }
  while Last.Children.Count>0 do Last:=TMathNode(Last.Children[Last.Children.Count-1]);
  for Region in FDraft.Regions do if (Region.ID>=Node.ID) and (Region.ID<=Last.ID) and
    ((FActiveSlide=0) or (Region.Slide=0) or (Region.Slide=FActiveSlide)) then begin
    R:=Region.Bounds;
    if not Have then begin Result:=R; Have:=True; end
    else Result:=Rect(Min(Result.Left,R.Left),Min(Result.Top,R.Top),
      Max(Result.Right,R.Right),Max(Result.Bottom,R.Bottom));
  end;
  if Have then OffsetRect(Result,ImageLeft,ImageTop);
end;
function TMathEditor.EditingFormulaBounds:TRect;
var FormulaNode:TMathNode;
begin
  Result:=Rect(0,0,0,0); if not InMath then Exit;
  FormulaNode:=CurrentNode;
  FormulaNode:=ContainingFormula(FormulaNode);
  if FormulaNode=nil then FormulaNode:=FRoot;
  Result:=NodeBounds(FormulaNode);
end;
function TMathEditor.CommandContextNode(out CommandName:string):TMathNode;
var N:TMathNode; P:Integer; Source,Command:string;
begin
  CommandName:=''; Result:=nil; N:=CurrentNode;
  while N<>nil do begin
    Source:='';
    if N.Kind in [mkCommand,mkTextCommand,mkRaw] then Source:=N.Text
    else if N.Kind in [mkGroup,mkFormula,mkEnvironment] then Source:=TrimLeft(N.Prefix)
    else if N.Kind in [mkDefinition,mkUnknownCommand] then Source:=N.TeX;
    P:=1; Command:=ReadTeXCommand(Source,P);
    if Command<>'' then begin
      CommandName:='\'+Command;
      if Command='begin' then CommandName:=CommandName+'{'+ReadTeXGroup(Source,P,'{','}')+'}'
      else if IsDelimiterGroup(N) or
        ((Pos('big',Command)=1) and (N.Suffix<>'')) then
        CommandName:=Trim(N.Prefix)+string(' … ')+Trim(N.Suffix);
      Exit(N);
    end;
    if (N.Kind=mkFormula) and (Source<>'') then begin CommandName:=Source+string('…')+N.Suffix; Exit(N); end;
    N:=N.Parent;
  end;
end;
function TMathEditor.CommandContext(out CommandName:string; out Bounds:TRect):Boolean;
begin
  Bounds:=NodeBounds(CommandContextNode(CommandName));
  Result:=(CommandName<>'') and not Bounds.IsEmpty;
end;
procedure TMathEditor.PaintCommandContext;
var LabelText:string; Bounds:TRect;
begin
  if FPagedEditing then begin PaintPageCaptions; Exit; end;
  if not CommandContext(LabelText,Bounds) then Exit;
  { The layout already displays the environment name below its contents. }
  if Copy(LabelText,1,7)='\begin{' then Exit;
  Canvas.Font.Name:=FSourceFontName; if Canvas.Font.Name='' then Canvas.Font.Name:='monospace';
  Canvas.Font.Size:=9; Canvas.Font.Style:=[];
  Canvas.Font.Color:=clGray; Canvas.Brush.Style:=bsClear;
  Canvas.Brush.Color:=PaperColor;
  if Assigned(FBackgroundPaint) then Canvas.Brush.Style:=bsClear else Canvas.Brush.Style:=bsSolid;
  Canvas.TextOut(EnsureRange(Bounds.Left,0,Max(0,ClientWidth-Canvas.TextWidth(LabelText))),
    Bounds.Bottom+3,LabelText);
  Canvas.Brush.Style:=bsSolid;
end;
{$I matheditorpage.inc}
procedure TMathEditor.PaintSourceFrame;
var R,B:TRect; Boxes:TSelectionRects; Hovered:Boolean;
begin
  Boxes:=SourceFrameRects; if Length(Boxes)=0 then Exit;
  B:=SourceDisclosureBounds;
  Hovered:=PtInRect(B,FSourceHover);
  for R in Boxes do Hovered:=Hovered or PtInRect(R,FSourceHover);
  if not Hovered then Exit;
  DrawSelectionOutline(Canvas,Boxes,clGray,1,psDash);
  if B.Width>0 then DrawSourceDisclosure(Canvas,B,False);
end;
procedure TMathEditor.ConfigureTextStyle(const Style:TTeXTextStyle; TextColor:TColor);
begin
  if FTextStyleOverride=nil then FTextStyleOverride:=TEditorTextStyle.Create;
  FTextStyleOverride.Style:=Style; FTextStyleOverride.Color:=TextColor; InvalidateDraft; Invalidate;
end;
procedure TMathEditor.SetPreserveColors(Value:Boolean);
begin
  if FPreserveColors=Value then Exit; FPreserveColors:=Value;
  if FDraft<>nil then FDraft.PreserveColors:=Value; Invalidate;
end;
procedure TMathEditor.PaintContinuation(Target:TCanvas; const Offset:TPoint);
var Original:TCanvas;
begin
  { Draw another column from this editor's live tree. Keep input and caret
    coordinates in the original draft outside this paint call. }
  Original:=Canvas;
  try
    Canvas:=Target; FPaintOffset:=Offset;
    Paint;
  finally Canvas:=Original; FPaintOffset:=Point(0,0); end;
end;
procedure TMathEditor.Paint;
var R:TRect; N:TMathNode; Chosen,Position,A,B:Integer; Regions:TDraftRegions; P,Q:TPoint; Ink:TColor; CodeField:Boolean;
begin
  Ink:=InkColor; if FPreserveColors then Ink:=clBlack;
  Canvas.Brush.Style:=bsSolid;
  if Assigned(FBackgroundPaint) then FBackgroundPaint(Self)
  else begin Canvas.Brush.Color:=PaperColor; Canvas.FillRect(ClientRect); end;
  if FReadOnly and FDeferLayout and LayoutPending then begin
    if (FDraft<>nil) and (FDraft.RootBox<>nil) then FDraft.Paint(Canvas,nil,nil,ImageLeft,ImageTop,False);
    Canvas.Brush.Style:=bsClear; Canvas.Pen.Color:=clGray; Canvas.Pen.Width:=1;
    if FPreviewFrame=1 then Canvas.Pen.Color:=$16A9CF else if FPreviewFrame=2 then Canvas.Pen.Color:=$3535DC;
    Canvas.Rectangle(1,1,Width-1,Height-1); Exit;
  end;
  EnsureDraft; FDraft.SourceHover:=Point(FSourceHover.X-ImageLeft,FSourceHover.Y-ImageTop)-FPaintOffset;
  FDraft.Paint(Canvas,nil,nil,ImageLeft,ImageTop,False);
  Canvas.Pen.Color:=Ink; Canvas.Pen.Width:=1; Canvas.Pen.Style:=psSolid;
  for R in LinkUnderlineRects do begin Canvas.MoveTo(R.Left,R.Bottom-1); Canvas.LineTo(R.Right,R.Bottom-1); end;
  if FPreviewFrame<>0 then begin
    Canvas.Brush.Style:=bsClear; Canvas.Pen.Width:=2;
    if FPreviewFrame=1 then Canvas.Pen.Color:=$16A9CF else Canvas.Pen.Color:=$3535DC;
    Canvas.Rectangle(1,1,Width-1,Height-1); Canvas.Pen.Width:=1; Canvas.Brush.Style:=bsSolid;
  end;
  try
  if FReadOnly then begin
    PaintSelection;
    Exit;
  end;
  PaintSelection;
  if GeneratedTextActive then begin
    R:=GeneratedCaretBounds; Canvas.Pen.Color:=Ink; Canvas.Pen.Width:=2;
    Canvas.MoveTo(R.Left,R.Top-1); Canvas.LineTo(R.Left,R.Bottom+1); Exit;
  end;
  PaintCommandContext;
  N:=CurrentNode; if N=nil then Exit;
  CodeField:=(N.Parent<>nil) and (N.Parent.Kind in [mkUnknownCommand,mkComment]);
  if CodeField then Ink:=SourceForegroundColor;
  Regions:=ActiveRegions; Chosen:=CaretRegion(Regions);
  Canvas.Brush.Style:=bsClear; Canvas.Pen.Color:=$BE6A21; Canvas.Pen.Width:=1;
  if (Chosen>=0) and not InMath and not SelectionRange(A,B) then
  begin R:=Regions[Chosen].Bounds; InflateRect(R,2,2); Canvas.Rectangle(R); end;
  if Chosen>=0 then
  begin
    Position:=EnsureRange(FCaret-Regions[Chosen].FirstChar,0,Regions[Chosen].CharCount);
    if N.Kind in [mkCommand,mkTextCommand] then
      if FCaret=0 then Position:=0 else Position:=Regions[Chosen].CharCount;
    Regions[Chosen].CaretLine(Position,P,Q);
    if (SourceCaret=FOptionalResumeOffset) and (MissingOptionalArgument(N)<>nil) then begin
      P.X:=CaretPoint.X; Q.X:=P.X;
    end;
    Canvas.Pen.Color:=Ink; Canvas.Pen.Style:=psSolid; Canvas.Pen.Width:=2;
    if (Position=0) or (Position=Regions[Chosen].CharCount) then Canvas.Pen.Width:=3;
    if P.X=Q.X then begin Dec(P.Y); Inc(Q.Y); end;
    Canvas.MoveTo(P.X,P.Y); Canvas.LineTo(Q.X,Q.Y);
  end;
  if Chosen<0 then
  begin
    Canvas.Pen.Color:=Ink; Canvas.Pen.Width:=2;
    Canvas.MoveTo(10,10); Canvas.LineTo(10,30);
  end;
  if FIMEPreedit<>'' then begin
    P:=CaretPoint; Canvas.Font.Name:=Font.Name; Canvas.Font.Size:=Font.Size;
    Canvas.Font.Color:=Ink; Canvas.Brush.Style:=bsSolid; Canvas.Brush.Color:=PaperColor;
    if CodeField then begin
      Canvas.Brush.Color:=SourceBackgroundColor;
      if FSourceFontName<>'' then Canvas.Font.Name:=FSourceFontName;
      if FSourceFontPixels>0 then Canvas.Font.Height:=-FSourceFontPixels;
    end;
    Canvas.TextOut(P.X,P.Y-Canvas.TextHeight(FIMEPreedit) div 2,FIMEPreedit);
    Canvas.Pen.Width:=1; Canvas.MoveTo(P.X,P.Y+12); Canvas.LineTo(P.X+Canvas.TextWidth(FIMEPreedit),P.Y+12);
  end;
  Canvas.Pen.Width:=1; Canvas.Brush.Style:=bsSolid;
  finally
    { Source controls stay above selection, caret and subsequent line content. }
    if not FReadOnly or FPagedEditing then begin
      FDraft.PaintSourceControls(Canvas,ImageLeft,ImageTop); PaintSourceFrame;
    end;
  end;
end;
procedure TMathEditor.SelectField(Index:Integer);
begin

  if FFields.Count=0 then Exit;
  FSelectionAnchor:=-1; FSelectionFocus:=-1;
  FActive:=EnsureRange(Index,0,FFields.Count-1); FSelected:=True; FCaret:=0;
  NotifySelection;
  Invalidate;
end;
procedure TMathEditor.NextField(Delta:Integer);
begin
  if FFields.Count=0 then Exit;
  SelectField((FActive+Delta+FFields.Count) mod FFields.Count);
end;
procedure TMathEditor.SnapProseCaret(Delta:Integer);
var N:TMathNode; A,B:Integer;
begin
  if UnitTokenAt(FCaret,A,B) then begin
    if Delta<0 then FCaret:=A else FCaret:=B;
  end;
  N:=CurrentNode; if (N=nil) or (N.Kind<>mkProse) then Exit;
  if IsVerbatimField(N) then begin
    if (UTF8Copy(N.Text,FCaret,1)=#13) and (UTF8Copy(N.Text,FCaret+1,1)=#10) then Inc(FCaret,Delta);
    Exit;
  end;
  if IsCodeField(N) then Exit;
  if InterwordSpace(N.Text,FCaret,A,B) and (FCaret>A) and (FCaret<B) then
    if Delta<0 then FCaret:=A else FCaret:=B;
end;
function TMathEditor.NativeUnitField:Boolean;
var N:TMathNode; Info:TMacroInfo;
begin
  Result:=False; N:=CurrentNode;
  while (N<>nil) and (N.Kind<>mkCommand) do N:=N.Parent;
  if (N=nil) or not N.NativePackage then Exit;
  LoadRegistry;
  Info:=FRegistry.Find(Copy(N.Text,2,MaxInt));
  Result:=(Info<>nil) and (Info.PreviewAdapter='units');
end;
function TMathEditor.UnitTokenAt(Offset:Integer; out First,Last:Integer):Boolean;
var P,A:Integer; S:string;
begin
  Result:=False; if not NativeUnitField then Exit;
  S:=CurrentNode.Text; P:=1;
  while P<=Length(S) do begin
    if S[P]<>'\' then begin Inc(P); Continue; end;
    A:=P; ReadTeXCommand(S,P); First:=FieldCharOffset(S,A-1); Last:=FieldCharOffset(S,P-1);
    if (Offset>First) and (Offset<Last) then Exit(True);
  end;
end;
{ Share exact source ranges between keyboard navigation and row/column
  operations. A nested matrix owns its separators and equation labels
  stay with their original row. }
function MathGridCells(Body:TMathNode; Position:Integer; out Cells,Marks:TSourceRanges;
  CopyRow:Boolean=False):Integer;
var I,At,After,Start,Row,Col,Count,MarkCount:Integer; Child:TMathNode; Empty:Boolean;
  procedure Append(var Ranges:TSourceRanges; var Used:Integer; A,B:Integer);
  begin
    if Used=Length(Ranges) then SetLength(Ranges,Max(8,Used*2));
    Ranges[Used].Start:=A; Ranges[Used].Finish:=B;
    Ranges[Used].Row:=Row; Ranges[Used].Col:=Col; Inc(Used);
  end;
  procedure FinishCell;
  begin
    if Position>=Start then Result:=Count;
    Append(Cells,Count,Start,At);
  end;
begin
  Result:=0; Cells:=nil; Marks:=nil; Count:=0; MarkCount:=0;
  Row:=0; Col:=0; At:=MathSourceOffset(Body); Start:=At; Empty:=True;
  for I:=0 to Body.Children.Count-1 do begin
    Child:=TMathNode(Body.Children[I]); After:=At+MathSourceLength(Child);
    if Child.GridSeparator then begin
      FinishCell;
      if Child.RowBreak then begin Inc(Row); Col:=0; end else Inc(Col);
      Start:=After; Empty:=True;
    end else if Child.Intertext then begin
      Append(Marks,MarkCount,At,After);
      if (Col>0) or not Empty then begin FinishCell; Inc(Row); Col:=0; end;
      Start:=After; Empty:=True;
    end else begin
      { A duplicated row keeps its numbering policy and drops unique labels and tags. }
      if Child.EquationMark and not (CopyRow and (Child.Kind=mkRaw)) then Append(Marks,MarkCount,At,After);
      if (Child.Kind<>mkText) or (Trim(Child.Text)<>'') then Empty:=False;
    end;
    At:=After;
  end;
  FinishCell; SetLength(Cells,Count); SetLength(Marks,MarkCount);
end;
function TMathEditor.MoveGridRow(Delta:Integer):Boolean;
var Env,N:TMathNode; Cells,Marks:TSourceRanges; I,K,Current,Target,Position,Desired,Best:Integer; SourceIndex:TMathSourceIndex;
begin
  Result:=False; Env:=CurrentMathGrid;
  if Env=nil then Exit;
  SourceIndex:=TMathSourceIndex.Create(FRoot);
  try
  Position:=SourceCaret;
  Current:=MathGridCells(TMathNode(Env.Children[0]),Position,Cells,Marks);
  Target:=-1;
  for I:=0 to High(Cells) do if (Cells[I].Row=Cells[Current].Row+Delta) and (Cells[I].Col<=Cells[Current].Col) then Target:=I;
  if Target<0 then Exit;
  Desired:=Cells[Target].Start+EnsureRange(Position-Cells[Current].Start,0,Cells[Target].Finish-Cells[Target].Start);
  Best:=-1;
  for I:=0 to FFields.Count-1 do begin
    N:=TMathNode(FFields[I]); K:=MathSourceOffset(N);
    if (K>=Cells[Target].Start) and (K<=Cells[Target].Finish) then begin
      Best:=I; FCaret:=FieldCharOffset(N.Text,Desired-K);
      if K+Length(N.Text)>=Desired then Break;
    end;
  end;
  finally SourceIndex.Free; end;
  if Best<0 then SetSourceCaret(Desired)
  else begin
    FActive:=Best; FVerticalRun:=False; FSelectionAnchor:=-1; FSelectionFocus:=-1;
  end;
  FSelected:=False; Invalidate; Result:=True;
end;
function TMathEditor.EditList(Key:Word):Boolean;
var Item,Env,Body,N:TMathNode; A,B,P,I,Index,EnvStart,EnvEnd,ContentStart:Integer; Content,Replacement:string;
  function ItemBodyStart(Node:TMathNode):Integer;
  begin
    Result:=MathSourceOffset(Node);
    if Node.Children.Count>0 then Result:=MathSourceOffset(TMathNode(Node.Children.Last));
  end;
begin
  Result:=False; Item:=CurrentNode;
  while (Item<>nil) and not ((Item.Kind=mkGroup) and (Pos('\item',Item.Prefix)=1)) do begin
    if Item.Kind=mkOptional then Exit;
    Item:=Item.Parent;
  end;
  if Item=nil then Exit;
  Env:=Item.Parent; while (Env<>nil) and (Env.Kind<>mkEnvironment) do Env:=Env.Parent;
  if Env=nil then Exit;
  A:=Item.SourceStart; B:=A+MathSourceLength(Item); P:=SourceCaret;
  ContentStart:=ItemBodyStart(Item); Content:=Copy(FSource,ContentStart+1,B-ContentStart);
  if Key=VK_RETURN then begin
    Body:=Item.Parent; Index:=Body.Children.IndexOf(Item);
    if Trim(Copy(FSource,ContentStart+1,P-ContentStart))='' then
      for I:=Index-1 downto 0 do begin
        N:=TMathNode(Body.Children[I]);
        if Pos('\item',N.Prefix)<>1 then Continue;
        if Trim(Copy(N.TeX,Length(N.Prefix)+1,MaxInt))='' then begin Result:=True; Exit; end;
        Break;
      end;
    if Trim(Copy(FSource,P+1,B-P))='' then
      for I:=Index+1 to Body.Children.Count-1 do begin
        N:=TMathNode(Body.Children[I]);
        if Pos('\item',N.Prefix)<>1 then Continue;
        if Trim(Copy(N.TeX,Length(N.Prefix)+1,MaxInt))='' then begin
          SetSourceCaret(ItemBodyStart(N)); Result:=True; Exit;
        end;
        Break;
      end;
    if Trim(Content)<>'' then begin
      Replacement:=LineEnding+'\item '; Commit(ReplaceSourceRange(FSource,P,P,Replacement),P+Length(Replacement)); Result:=True; Exit;
    end;
    { Repeated Enter keeps one editable empty item. }
    Result:=True; Exit;
  end else if Key=VK_BACK then begin if Trim(Copy(FSource,ContentStart+1,P-ContentStart))<>'' then Exit; end
  else if (Key=VK_DELETE) and (Trim(Content)<>'') then Exit;
  Body:=Item.Parent; Index:=Body.Children.IndexOf(Item);
  for I:=Index-1 downto 0 do begin
    N:=TMathNode(Body.Children[I]);
    if Pos('\item',N.Prefix)=1 then begin
    Commit(ReplaceSourceRange(FSource,A,B,Content),A); Result:=True; Exit;
    end;
  end;
  EnvStart:=Env.SourceStart; EnvEnd:=EnvStart+MathSourceLength(Env);
  Replacement:=Copy(FSource,1,EnvStart)+Content;
  for I:=Index+1 to Body.Children.Count-1 do if Pos('\item',TMathNode(Body.Children[I]).Prefix)=1 then begin
    Replacement:=Replacement+Env.Prefix+Copy(FSource,B+1,EnvEnd-B);
   Commit(Replacement+Copy(FSource,EnvEnd+1,MaxInt),EnvStart); Result:=True; Exit;
  end;
  Commit(Replacement+Copy(FSource,EnvEnd+1,MaxInt),EnvStart); Result:=True;
end;
function TMathEditor.BreakEnvironmentLine(Soft:Boolean):Boolean;
var N:TMathNode; A,B:Integer; Value:string;
begin
  Result:=False; if InMath then Exit;
  N:=CurrentNode;
  while N<>nil do begin
    if N.Kind=mkOptional then Exit;
    if N.Kind=mkEnvironment then Break;
    N:=N.Parent;
  end;
  if N=nil then Exit; LoadRegistry;
  if not ((N.Text='proof') or FRegistry.IsTheorem(N.Text)) then Exit;
  { Both Enter variants use a paragraph break; no forced line command. }
  begin
    if not SelectionRange(A,B) then begin A:=SourceCaret; B:=A; end;
    while (A>0) and (FSource[A] in [' ',#9,#10,#13]) do Dec(A);
    while (B<Length(FSource)) and (FSource[B+1] in [' ',#9,#10,#13]) do Inc(B);
    Value:=LineEnding+LineEnding;
   Commit(ReplaceSourceRange(FSource,A,B,Value),A+Length(Value));
  end;
  Result:=True;
end;
function TMathEditor.FractionNeighbor(Delta:Integer):TMathNode;
var N,P:TMathNode; I,First:Integer;
begin
  Result:=nil; N:=CurrentNode;
  if IsCodeField(N) then Exit;
  while (N<>nil) and (N.Parent<>nil) do begin
    P:=N.Parent; First:=P.FractionStart;
    if First>=0 then begin
      I:=P.Children.IndexOf(N);
      if (I>=First) and (I+Delta>=First) and (I+Delta<P.Children.Count) then
        Exit(TMathNode(P.Children[I+Delta]));
    end;
    N:=P;
  end;
end;
function InsideNode(N,Parent:TMathNode):Boolean;
begin
  while (N<>nil) and (N<>Parent) do N:=N.Parent;
  Result:=N<>nil;
end;
function FieldDistance(const R:TDraftRegion; Field:TMathNode; X:Integer; out Offset:Integer):Integer;
var I,D:Integer;
begin
  Result:=MaxInt; Offset:=R.FirstChar;
  for I:=0 to R.CharCount do begin
    if (Field.Kind in [mkCommand,mkTextCommand]) and (I<>0) and (I<>R.CharCount) then Continue;
    D:=Abs(R.CaretX(I)-X);
    if D<Result then begin Result:=D; Offset:=R.FirstChar+I; end;
  end;
end;
function TMathEditor.MoveVertical(Delta:Integer; Excluded:TMathNode):Boolean;
var Regions:TDraftRegions; Current:TPoint; I,RowY,BestY,BestX,X,DX,CY,Offset,Stop,CurrentOffset,TableStart,TableEnd,Slide:Integer;
    N,Target,LastTable,Within:TMathNode;
  function Candidate(ID:Integer):TMathNode;
  var Table:TMathNode;
  begin
    Result:=FDraft.FieldLookup.Find(ID); if Result=nil then Exit;
    if ((Excluded<>nil) and InsideNode(Result,Excluded)) or
       ((Within<>nil) and not InsideNode(Result,Within)) then Exit(nil);
    Table:=Result; while (Table<>nil) and (Table.Kind<>mkTable) do Table:=Table.Parent;
    if Table=nil then Exit;
    if Table<>LastTable then begin
      LastTable:=Table; TableStart:=Table.SourceStart;
      TableEnd:=TableStart+MathSourceLength(Table);
    end;
    if ((Delta>0) and (CurrentOffset>=TableEnd)) or
       ((Delta<0) and (CurrentOffset<=TableStart)) then Result:=nil;
  end;
begin
  Result:=False; Within:=nil;
  if Excluded=nil then begin
    Within:=FractionNeighbor(Delta);
    if (Within=nil) and MoveGridRow(Delta) then begin NotifySelection; Exit(True); end;
  end;
  EnsureDraft; Current:=CaretPoint; Dec(Current.Y,ImageTop);
  if not FVerticalRun then FVerticalX:=Current.X;
  FVerticalRun:=True; X:=FVerticalX-ImageLeft; Regions:=FDraft.Regions;
  BestY:=MaxInt; RowY:=0; CurrentOffset:=SourceCaret; LastTable:=nil;
  { Pick the closest row in layout coordinates, then the nearest caret stop.
    Only fields on possible destination rows need a source lookup. }
  for I:=0 to High(Regions) do with Regions[I].Bounds do begin
    CY:=(Top+Bottom) div 2;
    if (Abs(CY-Current.Y)>=BestY) or ((CY-Current.Y)*Delta<=Max(3,(Bottom-Top) div 3)) then Continue;
    if Candidate(Regions[I].ID)=nil then Continue;
    BestY:=Abs(CY-Current.Y); RowY:=CY;
  end;
  if BestY=MaxInt then Exit;
  BestX:=MaxInt; Target:=nil; Offset:=0; Slide:=FActiveSlide;
  for I:=0 to High(Regions) do begin
    CY:=(Regions[I].Bounds.Top+Regions[I].Bounds.Bottom) div 2;
    if Abs(CY-RowY)>3 then Continue;
    N:=Candidate(Regions[I].ID); if N=nil then Continue;
    DX:=FieldDistance(Regions[I],N,X,Stop);
    if DX<BestX then begin BestX:=DX; Target:=N; Offset:=Stop; Slide:=Regions[I].Slide; end;
  end;
  if Target=nil then Exit;
  FActive:=FFields.IndexOf(Target); FActiveSlide:=Slide; FCaret:=EnsureRange(Offset,0,UTF8Length(CurrentNode.Text));
  FSelected:=False; SnapProseCaret(Delta); Invalidate; Result:=True;
  NotifySelection;
end;
procedure TMathEditor.MoveLineEdge(AtEnd:Boolean);
var Regions:TDraftRegions; N:TMathNode; I,K,Row,Offset,Edge,Caret:Integer; Found:Boolean;
begin
  if InMath or not FParagraph then begin
    if AtEnd then FCaret:=UTF8Length(CurrentNode.Text) else FCaret:=0;
    FSelected:=False; Exit;
  end;
  EnsureDraft; Regions:=ActiveRegions; Row:=0; Found:=False;
  for I:=0 to High(Regions) do
    if (FCaret>=Regions[I].FirstChar) and (FCaret<=Regions[I].FirstChar+Regions[I].CharCount) then begin
      Row:=Regions[I].Bounds.Top+Regions[I].Baseline; Found:=True;
    end;
  if not Found then Exit;
  Regions:=FDraft.Regions; Edge:=MaxInt; if AtEnd then Edge:=-1;
  for I:=0 to High(Regions) do begin
    if Abs(Regions[I].Bounds.Top+Regions[I].Baseline-Row)>2 then Continue;
    N:=FDraft.FieldLookup.Find(Regions[I].ID); if (N=nil) or IsCodeField(N) then Continue;
    K:=Regions[I].FirstChar; if AtEnd then Inc(K,Regions[I].CharCount);
    Offset:=MathSourceOffset(N)+FieldByteOffset(N.Text,K);
    if AtEnd then Edge:=Max(Edge,Offset) else Edge:=Min(Edge,Offset);
  end;
  if (Edge<0) or (Edge=MaxInt) then Exit;
  { The end of the final visual row also passes closing style delimiters. }
  if AtEnd then begin
    Found:=False;
    for I:=0 to High(Regions) do
      if Regions[I].Bounds.Top+Regions[I].Baseline>Row+2 then Found:=True;
    if not Found then Edge:=Length(TrimRight(FSource));
  end;
  Caret:=FSelectionAnchor; SetSourceCaret(Edge); FSelectionAnchor:=Caret; FSelected:=False; FVerticalRun:=False;
end;
procedure TMathEditor.MoveHorizontal(Delta:Integer; ByWord:Boolean);
var N,OldParent,Equation,Adjacent:TMathNode; Offset,Count:Integer;
  function Next:Boolean;
  begin Result:=(FActive+Delta>=0) and (FActive+Delta<FFields.Count); end;
  procedure Advance;
  begin
    Inc(FActive,Delta); N:=CurrentNode; Count:=UTF8Length(N.Text);
    FCaret:=IfThen(Delta<0,Count,0);
  end;
  function AtEdge:Boolean;
  begin
    if Delta>0 then Exit(FCaret>=Count);
    Result:=(FCaret=0) or (ByWord and (N.Kind=mkProse) and (N.Text<>'') and
      (N.Text[1] in [' ',#9,#10,#13]) and (Trim(N.Text)=''));
  end;
begin
  N:=CurrentNode; if N=nil then Exit;
  Count:=UTF8Length(N.Text);
  if FSelected then
  begin FCaret:=IfThen(Delta<0,0,Count); FSelected:=False; Exit; end;
  Offset:=SourceCaret; OldParent:=N.Parent;
  while Next and AtEdge do begin
    Advance;
    if not ByWord and ((SourceCaret<>Offset) or (N.Parent<>OldParent)) then Break;
  end;
  if ByWord or ((SourceCaret=Offset) and (N.Parent=OldParent)) then begin
    Equation:=nil;
    if ByWord and IsMathField(N) then Equation:=ContainingFormula(N);
    if Equation<>nil then begin
      { All editable fields of a formula are consecutive. }
      repeat
        FCaret:=IfThen(Delta<0,0,Count);
        if not Next then Break;
        Advance;
      until ContainingFormula(N)<>Equation;
    end else if N.Kind in [mkCommand,mkTextCommand] then FCaret:=IfThen(Delta<0,0,Count)
    else if ByWord then FCaret:=WordCaret(N.Text,FCaret,Delta)
    else FCaret:=EnsureRange(FCaret+Delta,0,Count);
    if ByWord and (Delta>0) then
      repeat
        if (FCaret=0) and (N.Kind=mkProse) then
          while (FCaret<Length(N.Text)) and (N.Text[FCaret+1] in [' ',#9,#10,#13]) do Inc(FCaret);
        if not (Next and AtEdge) then Break;
        Adjacent:=TMathNode(FFields[FActive+1]);
        if (Adjacent.Kind<>mkProse) or IsMathField(Adjacent) then Break;
        Advance;
      until False;
  end;
  while (N.Kind=mkText) and (N.Text='') and AtScriptBoundary(Offset) and Next do Advance;
  SnapProseCaret(Delta);
  FSelected:=False;
  NotifySelection;
end;
function TMathEditor.AtScriptBoundary(out Target:Integer; IncludeBase:Boolean):Boolean;
var Position:Integer;
begin
  Position:=SourceCaret; Target:=Position;
  if (Position>=0) and (Position<Length(FSource)) and (FSource[Position+1] in ['^','_']) then
    Target:=ScriptBoundaryEnd(FRoot,Position,IncludeBase);
  Result:=Target<>Position;
end;
procedure TMathEditor.HitField(X,Y:Integer);
var I,K,Best,BestRegion,Offset,Anchor:Integer;
    R:TRect; N,Candidate:TMathNode; Regions:TDraftRegions; InsideField:Boolean;
begin
  EnsureDraft; Regions:=FDraft.Regions;
  FVerticalRun:=False;
  { A click after the final insertion stop belongs to the paragraph end,
    even when italic ink overhangs that stop or a closing style has no ink. }
  if FParagraph and (FFields.Count>0) then begin
    N:=TMathNode(FFields.Last);
    if N.Kind=mkProse then
      for I:=High(Regions) downto 0 do if Regions[I].ID=N.ID then begin
        if Regions[I].AxisWidth<>0 then Break;
        R:=Regions[I].Bounds; K:=Regions[I].CharCount;
        Offset:=R.Right; if K<Length(Regions[I].Stops) then Offset:=R.Left+Regions[I].Stops[K];
        InsideField:=False;
        if (X>=Offset) and (Y>=R.Top-2) and (Y<=R.Bottom+2) then
          for K:=0 to High(Regions) do if (X>=Regions[K].Bounds.Left-2) and (X<=Regions[K].Bounds.Right+2) and
            (Y>=Regions[K].Bounds.Top) and (Y<=Regions[K].Bounds.Bottom) then
          begin
            Candidate:=FDraft.FieldLookup.Find(Regions[K].ID);
            if (Candidate<>nil) and (Candidate<>N) and (Candidate.Kind in [mkText,mkProse]) and
              (Candidate.Text<>'') then begin InsideField:=True; Break; end;
          end;
        if (X>=Offset) and (Y>=R.Top-2) and (Y<=R.Bottom+2) and not InsideField then begin
          Anchor:=FSelectionAnchor; SetSourceCaret(Length(TrimRight(FSource))); FSelectionAnchor:=Anchor; Invalidate; Exit;
        end;
        Break;
      end;
  end;
  if FDelimiters.Hit(FRoot,Regions,X,Y,Offset) then begin
    Anchor:=FSelectionAnchor; SetSourceCaret(Offset); FSelectionAnchor:=Anchor;
    NotifySelection;
    Exit;
  end;
  FSelectionFocus:=-1;
  N:=HitMathField(Regions,FDraft.FieldLookup,X,Y,BestRegion,Offset);
  if N=nil then Exit;
  Best:=FFields.IndexOf(N); if Best<0 then Exit;
  FActive:=Best; FActiveSlide:=Regions[BestRegion].Slide;
  FSelected:=False; FCaret:=Offset; SnapProseCaret(1);
  if AtScriptBoundary(Offset,True) then begin
    Anchor:=FSelectionAnchor; SetSourceCaret(Offset); FSelectionAnchor:=Anchor;
  end;
  NotifySelection;
  Invalidate;
end;
function TMathEditor.GeneratedAt(X,Y:Integer; out Command:string; out Target:Integer):Boolean;
var Region:TDraftRegion; Link:TDraftLink; N:TMathNode; P:Integer;
begin
  EnsureDraft; Result:=False; Target:=-1; Command:=''; Dec(X,ImageLeft); Dec(Y,ImageTop);
  for Region in FDraft.Regions do if PtInRect(Region.Bounds,Point(X,Y)) then begin
    N:=FDraft.FieldLookup.Find(Region.ID); if N=nil then Continue;
    P:=1; Command:=ReadTeXCommand(N.Text,P);
    if IsGeneratedTeXCommand(Command) and not IsCodeField(N) then begin
      for Link in FDraft.Links do if ((Link.ID=N.ID) or (Link.ID<0)) and PtInRect(Link.Bounds,Point(X,Y)) then Target:=Link.Offset;
      Exit(True);
    end;
  end;
end;
procedure TMathEditor.MouseDown(Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
var Anchor,I:Integer; C:TWinControl; Inside:Boolean; Selected:TSelectionRects;
    Scrolls:array of record Control:TScrollBox; X,Y:Integer; end; GeneratedCommand:string; Target:Integer; FormulaToggle:Boolean;
  procedure SaveScroll;
  begin
    Scrolls:=nil; C:=Parent;
    while C<>nil do begin
      if C is TScrollBox then begin
        I:=Length(Scrolls); SetLength(Scrolls,I+1); Scrolls[I].Control:=TScrollBox(C);
        Scrolls[I].X:=TScrollBox(C).HorzScrollBar.Position;
        Scrolls[I].Y:=TScrollBox(C).VertScrollBar.Position;
      end;
      C:=C.Parent;
    end;
  end;
  procedure RestoreScroll;
  var J:Integer;
  begin
    for J:=0 to High(Scrolls) do SetPreviewScroll(Scrolls[J].Control,Scrolls[J].X,Scrolls[J].Y);
  end;
begin
  SetMathShortcut('');
  SaveScroll;
  if FReadOnly and not FPagedEditing then EnsureDraft;
  UpdateSourceHover(X,Y);
  if not FReadOnly and (Button=mbLeft) and SourceToggleAt(X,Y,Target,FormulaToggle) then begin
    try ToggleSourceAt(Target,FormulaToggle); FLinkClick:=True; if CanFocus then SetFocus;
    finally RestoreScroll; end;
    Exit;
  end;
  if GeneratedMouseDown(Button,Shift,X,Y) then Exit;
  if (Button=mbLeft) and (ssCtrl in Shift) and Assigned(FGeneratedAction) and GeneratedAt(X,Y,GeneratedCommand,Target) then begin
    FGeneratedAction(Self,GeneratedCommand,Target,Target<0); FLinkClick:=True; Exit;
  end;
  if FReadOnly then begin inherited MouseDown(Button,Shift,X,Y); Exit; end;
  inherited MouseDown(Button,Shift,X,Y);
  if Button=mbRight then begin
    Inside:=False; Selected:=SelectedRects;
    for I:=0 to High(Selected) do Inside:=Inside or PtInRect(Selected[I],Point(X,Y));
    if not Inside then begin
      FSelectionAnchor:=-1; FSelectionFocus:=-1;
      ClickPreview(X-ImageLeft,Y-ImageTop,ClientWidth,ClientHeight);
    end;
    Exit;
  end;
  if Button<>mbLeft then Exit;
  FLinkClick:=False;
  if (ssCtrl in Shift) and Assigned(FSourceLink) then begin
    ClickPreview(X-ImageLeft,Y-ImageTop,ClientWidth,ClientHeight);
    FSourceLink(Self,SourceCaret,FLinkClick);
    if FLinkClick then Exit;
  end;
  Cursor:=crIBeam;
  FDragPoint:=Point(X,Y); FMouseMoved:=False; FVerticalRun:=False;
  FDragging:=True;
  Anchor:=SourceCaret;
  if CanFocus then SetFocus;
  ClickPreview(X-ImageLeft,Y-ImageTop,ClientWidth,ClientHeight);
  if not (ssShift in Shift) then FSelectionAnchor:=SourceCaret
  else if FSelectionAnchor<0 then FSelectionAnchor:=Anchor;
  FDragging:=True; MouseCapture:=True;
  if Assigned(FDocumentGesture) then FDocumentGesture(Self,ClientToScreen(Point(X,Y)),0,Shift);
  RestoreScroll;
end;
procedure TMathEditor.TrackSelection(Shift:TShiftState; X,Y:Integer; Finish:Boolean);
var P:TPoint;
begin
  if not FDragging then Exit;
  P:=Point(X,Y);
  { Ignore border jitter at mouse-down. The final position can arrive
    with a released button mask or directly in the button-up event. }
  if not FMouseMoved then FMouseMoved:=(Abs(X-FDragPoint.X)>3) or (Abs(Y-FDragPoint.Y)>3);
  if FMouseMoved and Assigned(FDocumentGesture) and
    (not Finish or (FPagedEditing and (P<>FDragPoint))) then begin
    FDragPoint:=P;
    FDocumentGesture(Self,ClientToScreen(P),1,Shift);
  end;
  if Finish then begin
    CancelSelectionDrag;
    if Assigned(FDocumentGesture) then FDocumentGesture(Self,ClientToScreen(P),2,Shift);
  end;
end;
procedure TMathEditor.MouseMove(Shift:TShiftState; X,Y:Integer);
var Space,FormulaToggle:Boolean; Target:Integer;
begin
  inherited MouseMove(Shift,X,Y);
  UpdateSourceHover(X,Y);
  FLinkMouse:=Point(X,Y); FLinkTimer.Enabled:=not FDragging; UpdateLinkHover((ssCtrl in Shift) and not FDragging);
  if GeneratedTextActive then begin
    if FDragging and (ssLeft in Shift) then begin FGeneratedFocus:=GeneratedHit(X,Y); FMouseMoved:=True; Invalidate; end;
    if not FDragging and SourceToggleAt(X,Y,Target,FormulaToggle) then Cursor:=crHandPoint;
    Exit;
  end;
  if FReadOnly and not FPagedEditing then Exit;
  if not FDragging then begin
    if (FLinkFirst>=0) or SourceToggleAt(X,Y,Target,FormulaToggle) or (ClickableFieldAt(X,Y,Space)>=0) or
      (RuleAt(X,Y)<>nil) then Cursor:=crHandPoint else Cursor:=crIBeam;
    Exit;
  end;
  if FReadOnly then Exit;
  TrackSelection(Shift,X,Y,not MouseCapture or not (ssLeft in Shift));
  if not FDragging or Assigned(FDocumentGesture) then Exit;
  ClickPreview(X-ImageLeft,Y-ImageTop,ClientWidth,ClientHeight);
  FSelected:=False; Invalidate;
end;
procedure TMathEditor.MouseUp(Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
var A,B:Integer;
begin
  inherited MouseUp(Button,Shift,X,Y);
  if FReadOnly then Exit;
  if FLinkClick then begin FLinkClick:=False; Exit; end;
  if GeneratedTextActive then begin FDragging:=False; MouseCapture:=False; Exit; end;
  if Button=mbLeft then
  begin
    TrackSelection(Shift,X,Y,True);
    NotifySelection;
    if not FMouseMoved and not (ssShift in Shift) and not SelectionRange(A,B) then begin
      if ActivateOptionalArgument then Exit;
      if Assigned(FFigureEdit) and (CurrentNode<>nil) and
        ((Pos('\includegraphics',CurrentNode.Text)=1) or (Pos('\includepdf',CurrentNode.Text)=1)) then FFigureEdit(Self)
      else if not EditSpaceAt(X,Y) and not EditInputAt(X,Y) then EditReferenceAt(X,Y);
    end;
  end;
end;
function TMathEditor.DoMouseWheel(Shift:TShiftState; WheelDelta:Integer; MousePos:TPoint):Boolean;
var C:TWinControl; S:TScrollBox;
begin
  FVerticalRun:=False;
  C:=Parent;
  while C<>nil do begin
    if C is TScrollBox then begin
      S:=TScrollBox(C);
      if S.VertScrollBar.Range>S.ClientHeight then begin
        SetPreviewScroll(S,S.HorzScrollBar.Position,S.VertScrollBar.Position-Round(WheelDelta/120*72));
        Exit(True);
      end;
    end;
    C:=C.Parent;
  end;
  Result:=inherited DoMouseWheel(Shift,WheelDelta,MousePos);
end;
procedure TMathEditor.DblClick;
begin inherited DblClick; SelectWord; end;
procedure TMathEditor.SelectWord;
var N,P:TMathNode; Cmd:string; K:Integer;
    A,B,Start:Integer;
begin
  if GeneratedTextActive then begin
    WordSelection(FGeneratedPreview.RenderedText,FGeneratedFocus,FGeneratedAnchor,FGeneratedFocus);
    Invalidate; Exit;
  end;
  if FReadOnly then Exit;
  N:=CurrentNode;
  P:=N; while P<>nil do begin
    K:=1; Cmd:=ReadTeXCommand(P.Text,K);
    if (Cmd='label') or (Cmd='tag') then begin EditAnnotation; Exit; end;
    if IsLabelReference(Cmd) then begin
      CancelSelectionDrag; SetSourceSelection(MathSourceOffset(P),MathSourceOffset(P)+MathSourceLength(P));
      if Assigned(FDocumentGesture) then FDocumentGesture(Self,Point(0,0),4,[]);
      Exit;
    end;
    P:=P.Parent;
  end;
  if (N=nil) or InMath or not (N.Kind in [mkProse,mkText]) then Exit;
  if N.Text='' then Exit;
  WordSelection(N.Text,FCaret,A,B);
  Start:=MathSourceOffset(N);
  CancelSelectionDrag;
  SetSourceSelection(Start+FieldByteOffset(N.Text,A),Start+FieldByteOffset(N.Text,B));
  if Assigned(FDocumentGesture) then FDocumentGesture(Self,Point(0,0),4,[]);
end;
procedure TMathEditor.DoEnter;
begin inherited DoEnter; Invalidate; end;
procedure TMathEditor.DoExit;
begin
  SetMathShortcut('');
  if not CommandActive then QueueFocusCompletion;
  inherited DoExit; Invalidate;
end;
procedure TMathEditor.QueueFocusCompletion;
begin
  CancelSelectionDrag;
  if FFocusCompletionQueued or (csDestroying in ComponentState) then Exit;
  FFocusCompletionQueued:=True;
  Application.QueueAsyncCall(@CompleteFocusEdit,0);
end;
procedure TMathEditor.CompleteFocusEdit(Data:PtrInt);
begin
  FFocusCompletionQueued:=False;
  { Source changes can resize or reparent the active editor. Do them after
    the widget set has finished its native focus transition. }
  if CommandActive and FCommandEdit.Focused then Exit;
  FinishCommand(False); FinishDefinitionEdit;
  FinishVisualSource;
end;
function TMathEditor.FinishVisualSource(Offset:Integer):Integer;
var Edits:TSourceEdits; Code:string; A,B:Integer;
begin
  Result:=Offset;
  if not FVisualSourceDirty or FFormattingSource or FReadOnly or FCodeOnly or
    IsCodeField(CurrentNode) or IsVerbatimField(CurrentNode) then Exit;
  FVisualSourceDirty:=False;
  Code:=FormatTeXFragment(FSource,FRegistry,Edits); if Code=FSource then Exit;
  GetSourceSelection(A,B); A:=Edits.MapOffset(A); B:=Edits.MapOffset(B);
  Result:=Edits.MapOffset(Offset);
  FSourcePreviewStart:=Edits.MapOffset(FSourcePreviewStart);
  FDefinitionSourceStart:=Edits.MapOffset(FDefinitionSourceStart);
  FDefinitionStart:=Edits.MapOffset(FDefinitionStart);
  FDiagramSourceStart:=Edits.MapOffset(FDiagramSourceStart);
  FCollapsedDiagramStart:=Edits.MapOffset(FCollapsedDiagramStart);
  FFormattingSource:=True;
  try Commit(Code,B); SetSourceSelection(A,B); finally FFormattingSource:=False; FVisualSourceDirty:=False; end;
end;
procedure TMathEditor.NotifyChange;
begin if Assigned(FChange) then FChange(Self); end;
function TMathEditor.SourceCaret:Integer;
var N:TMathNode;
begin
  N:=CurrentNode; if N=nil then Exit(0);
  Result:=MathSourceOffset(N)+FieldByteOffset(N.Text,FCaret);
end;
procedure TMathEditor.SetSourceCaret(Offset:Integer);
begin FVerticalRun:=False; Commit(FSource,EnsureRange(Offset,0,Length(FSource))); NotifySelection; end;
procedure TMathEditor.ReplaceSource(const Value:string; Caret:Integer);
begin Commit(Value,Caret); end;
{$I matheditorobjects.inc}
function TMathEditor.SplitParagraph(out Before,After:string):Boolean;
var N:TMathNode; Offset:Integer;
begin
  Result:=FParagraph and not InMath;
  if not Result then Exit;
  Offset:=SourceCaret;
  Before:=Copy(FSource,1,Offset); After:=Copy(FSource,Offset+1,MaxInt);
  N:=CurrentNode;
  while N<>nil do
  begin
    { Close and reopen formatting groups at a paragraph break. }
    if (N.Kind=mkGroup) and (N.Suffix='}') then
    begin Before:=Before+N.Suffix; After:=N.Prefix+After; end;
    N:=N.Parent;
  end;
end;
function TMathEditor.FormulaNames(Dest:TStrings):Integer;
var I:Integer; Current,N,Last:TMathNode;
begin
  Dest.Clear; Result:=-1; Last:=nil; Current:=ContainingFormula(CurrentNode);
  for I:=0 to FFields.Count-1 do begin
    N:=ContainingFormula(TMathNode(FFields[I]));
    if (N=nil) or (N=Last) then Continue;
    Last:=N;
    if N=Current then Result:=Dest.Count;
    Dest.Add('Formula '+IntToStr(Dest.Count+1)+'   '+N.TeX);
  end;
end;
procedure TMathEditor.SelectFormula(Index:Integer);
var I,J,Found:Integer; N,Last,Field:TMathNode;
begin
  Found:=-1; Last:=nil;
  for I:=0 to FFields.Count-1 do
  begin
    N:=ContainingFormula(TMathNode(FFields[I]));
    if (N=nil) or (N=Last) then Continue;
    Last:=N; Inc(Found);
    if Found=Index then
    begin
      for J:=I to FFields.Count-1 do
      begin
        Field:=TMathNode(FFields[J]);
        if ContainingFormula(Field)<>N then Break;
        if (Field.Kind in [mkText,mkCommand]) and (Trim(Field.Text)<>'') then
        begin SelectField(J); Exit; end;
      end;
      SelectField(I); Exit;
    end;
  end;
end;
procedure TMathEditor.SetTheoremEnvironment(const Environment:string);
var N:TMathNode; A,B,Offset:Integer; Body,Prefix,Suffix:string; Names:TStringList;
begin
  Names:=TStringList.Create;
  try
    TheoremNames(Names); Names.Add('proof');
    if Names.IndexOf(Environment)<0 then Exit;
    N:=CurrentNode;
    while (N<>nil) and not ((N.Kind=mkEnvironment) and (Names.IndexOf(N.Text)>=0)) do N:=N.Parent;
    Prefix:='\begin{'+Environment+'}'; Suffix:='\end{'+Environment+'}';
    if SelectionRange(A,B) then begin WrapSelection(Prefix,Suffix); Exit; end;
    A:=0; B:=Length(FSource); Body:=FSource; Offset:=SourceCaret;
    if N<>nil then begin
      A:=N.SourceStart; B:=A+MathSourceLength(N);
      Prefix:=Prefix+Copy(N.Prefix,Length('\begin{'+N.Text+'}')+1,MaxInt);
      Body:=N.BodySource(FSource);
      Offset:=EnsureRange(SourceCaret-A-Length(N.Prefix),0,Length(Body));
    end;

   Commit(Copy(FSource,1,A)+Prefix+Body+Suffix+Copy(FSource,B+1,MaxInt),A+Length(Prefix)+Offset);
  finally Names.Free; end;
end;
procedure TMathEditor.SetParagraphAlignment(const Environment:string);
var N:TMathNode; A,B,Offset:Integer; Body,Prefix,Suffix:string;
begin
  N:=CurrentNode;
  while (N<>nil) and not ((N.Kind=mkEnvironment) and
    ((N.Text='center') or (N.Text='flushleft') or (N.Text='flushright'))) do N:=N.Parent;
  A:=0; B:=Length(FSource); Body:=FSource; Offset:=SourceCaret;
  if N<>nil then begin
    A:=N.SourceStart; B:=A+MathSourceLength(N);
    Body:=N.BodySource(FSource);
    Offset:=EnsureRange(SourceCaret-A-Length(N.Prefix),0,Length(Body));
  end;
  Prefix:=''; Suffix:='';
  if Environment<>'' then begin Prefix:='\begin{'+Environment+'}'; Suffix:='\end{'+Environment+'}'; end;

  Commit(Copy(FSource,1,A)+Prefix+Body+Suffix+Copy(FSource,B+1,MaxInt),A+Length(Prefix)+Offset);
end;
function TMathEditor.UsesAMSMath:Boolean;
begin LoadRegistry; Result:=FRegistry.AMSMath; end;
procedure TMathEditor.SetFormulaKind(const Kind:string; InsertNew:Boolean);
var N,BodyNode,Child,OnlyChild:TMathNode; A,B,Offset,I,Count:Integer;
    Body,Prefix,Suffix,GridKind:string; Single,HasGrid,Unaligned:Boolean; Columns,MaxColumns:Integer;
begin
  N:=ContainingFormula(CurrentNode);
  Body:=' '; Single:=(Kind='inline') or (Kind='display') or (EquationKind(Kind)=ekEquation);
  Unaligned:=EquationKind(Kind) in [ekGather,ekMultline]; Columns:=1; MaxColumns:=1;
  if (N<>nil) and not InsertNew then
  begin
    A:=N.SourceStart; B:=A+MathSourceLength(N);
    BodyNode:=N.SourcePreview; if BodyNode=nil then BodyNode:=TMathNode(N.Children[0]);
    GridKind:=MathEnvironmentName(N);
    Count:=0; OnlyChild:=nil;
    for I:=0 to BodyNode.Children.Count-1 do
    begin
      Child:=TMathNode(BodyNode.Children[I]);
      if (Child.Kind=mkText) and (Trim(Child.Text)='') then Continue;
      Inc(Count); OnlyChild:=Child; if Count>1 then Break;
    end;
    if (Count=1) and (OnlyChild.Kind=mkEnvironment) and
       ((OnlyChild.Text='aligned') or (OnlyChild.Text='gathered')) then
    begin GridKind:=OnlyChild.Text; BodyNode:=TMathNode(OnlyChild.Children[0]); end;
    Body:=''; HasGrid:=False;
    for I:=0 to BodyNode.Children.Count-1 do
    begin
      Child:=TMathNode(BodyNode.Children[I]);
      if Child.GridSeparator then begin
        HasGrid:=True;
        if Child.RowBreak then Columns:=1
        else begin
          Inc(Columns); MaxColumns:=Max(MaxColumns,Columns);
          if Unaligned then begin Body+=' '; Continue; end;
        end;
      end;
      if Single and Child.EquationMark and (Child.Text<>'\label') then Continue;
      if Single and Child.Intertext and (Child.Children.Count>0) then
        Body+='\text'+TMathNode(Child.Children[0]).TeX+'\\'
      else Body:=Body+Child.TeX;
    end;
    if Single and HasGrid then
      if (GridKind='gathered') or (EquationKind(GridKind) in [ekGather,ekMultline]) then Body:='\begin{gathered}'+Body+'\end{gathered}'
      else Body:='\begin{aligned}'+Body+'\end{aligned}';
    if Body='' then Body:=' ';
  end
  else
  begin
    if N<>nil then A:=N.SourceStart+MathSourceLength(N) else A:=SourceCaret;
    B:=A;
    if (N=nil) and SelectionRange(A,B) then Body:=Copy(FSource,A+1,B-A);
  end;
  if Kind='inline' then begin Prefix:='$'; Suffix:='$'; end
  else if Kind='display' then begin Prefix:='\['; Suffix:='\]'; end
  else begin Prefix:='\begin{'+Kind+'}'; Suffix:='\end{'+Kind+'}'; end;
  if HasAlignmentCount(Kind) then Prefix+='{'+IntToStr((MaxColumns+1) div 2)+'}';
  if (N<>nil) and InsertNew and (Kind='inline') then Prefix:=' '+Prefix;
  Offset:=A+Length(Prefix);
  Commit(Copy(FSource,1,A)+Prefix+Body+Suffix+Copy(FSource,B+1,MaxInt),Offset);
  SetSourceCaret(Offset);
end;
function TMathEditor.CurrentMathGrid:TMathNode;
var EnvName:string;
begin
  Result:=CurrentNode;
  while Result<>nil do begin
    if Result.Intertext then Exit(nil);
    if (Result.Children.Count=1) and (TMathNode(Result.Children[0]).Kind=mkRow) then begin
      if (Result.Kind=mkGroup) and (Result.Parent<>nil) and
        ((Result.Parent.Text='\substack') or (Result.Parent.Text='\crampedsubstack')) then Exit;
      if Result.Kind in [mkEnvironment,mkFormula] then begin
        EnvName:=MathEnvironmentName(Result);
        if (MathGridKind(EnvName)<>mgNone) or (EquationKind(EnvName) in GridEquations) then Exit;
        if Result.Kind=mkFormula then Exit(nil);
      end;
    end;
    Result:=Result.Parent;
  end;
end;
function AlignmentPairs(Env:TMathNode; out First,After:Integer):Integer;
begin
  { Keep calculated pair counts under the author's control. }
  Result:=0;
  if not HasAlignmentCount(MathEnvironmentName(Env)) then Exit;
  First:=RPos('{',Env.Prefix); After:=Length(Env.Prefix)-1;
  if (First<=0) or (First>=After) or (Env.Prefix[After+1]<>'}') then Exit;
  Result:=StrToIntDef(Trim(Copy(Env.Prefix,First+1,After-First)),0);
end;
function TMathEditor.CanEditGrid(Operation:Integer):Boolean;
var Env:TMathNode; EnvName:string; First,After:Integer;
begin
  Result:=False; if not (Operation in [0..7]) then Exit;
  Env:=CurrentMathGrid; if Env=nil then Exit;
  if not (Operation in [3..5,7]) then Exit(True);
  EnvName:=MathEnvironmentName(Env);
  if HasAlignmentCount(EnvName) then Exit(AlignmentPairs(Env,First,After)>0);
  Result:=(MathGridKind(EnvName) in [mgMatrix,mgSmallMatrix]) or
    (EnvName='aligned') or (EquationKind(EnvName) in [ekAlign,ekFlush]);
end;
function TMathEditor.EditGrid(Operation:Integer):Boolean;
var Env:TMathNode; Cells,Marks:TSourceRanges;
    I,J,Current,Col,First,Last,A,B,Offset,Previous,Mark:Integer;
    Pairs,NewPairs,Columns,MaxColumns:Integer;
    Edited,Value,BreakText,EnvName:string;
  function GapEnd(Start,Finish:Integer):Integer;
  var Item:TSourceRange;
  begin
    { A row boundary may also contain an intertext paragraph. }
    for Item in Marks do if (Item.Start>=Start) and (Item.Start<Finish) then Exit(Item.Start);
    Result:=Finish;
  end;
  function Content(Start,Finish:Integer; KeepMarks:Boolean=False):string;
  begin
    Result:='';
    while (Mark<Length(Marks)) and (Marks[Mark].Start<Finish) do begin
      if Marks[Mark].Start>=Start then begin
        if KeepMarks then Result+=Copy(FSource,Marks[Mark].Start+1,Marks[Mark].Finish-Marks[Mark].Start)
        else Result+=Copy(FSource,Start+1,Marks[Mark].Start-Start);
        Start:=Marks[Mark].Finish;
      end;
      Inc(Mark);
    end;
    if not KeepMarks then Result+=Copy(FSource,Start+1,Finish-Start);
  end;
begin
  Result:=False; if not CanEditGrid(Operation) then Exit;
  Env:=CurrentMathGrid;
  Current:=MathGridCells(TMathNode(Env.Children[0]),SourceCaret,Cells,Marks,Operation=6);
  Mark:=0; Col:=Cells[Current].Col; Offset:=0;
  if Operation in [0..2,6] then begin
    First:=Current-Col; Last:=Current;
    while (Last<High(Cells)) and (Cells[Last+1].Col>0) do Inc(Last);
    A:=Cells[First].Start; B:=Cells[Last].Finish;
    if Operation=2 then begin
      Value:='';
      if Last<High(Cells) then B:=GapEnd(B,Cells[Last+1].Start)
      else if First=0 then Value:=' '
      else if GapEnd(Cells[First-1].Finish,A)=A then A:=Cells[First-1].Finish
      else begin
        EnvName:=MathEnvironmentName(Env);
        if NumberedEquation(EquationKind(EnvName),EnvName) then Value:='\notag';
      end;
    end else begin
      BreakText:='\\'+SourceLineBreak(FSource);
      if Operation=6 then Value:=Content(A,B)
      else Value:=' '+DupeString('& ',Last-First);
      if Operation=0 then begin B:=A; Value+=BreakText; end
      else begin A:=B; Value:=BreakText+Value; Offset:=Length(BreakText); end;
    end;
    Edited:=ReplaceSourceRange(FSource,A,B,Value); Inc(Offset,A);
  end else begin
    Edited:=''; Previous:=0; I:=0; MaxColumns:=0;
    while I<Length(Cells) do begin
      J:=I;
      while (J<High(Cells)) and (Cells[J+1].Col>0) do Inc(J);
      MaxColumns:=Max(MaxColumns,J-I+1);
      Last:=Min(I+Col,J); A:=Cells[Last].Start; B:=Cells[Last].Finish;
      if Operation=5 then begin
        if Last-I<Col then begin I:=J+1; Continue; end;
        Value:=Content(A,B,True);
        if Last<J then B:=Cells[Last+1].Start
        else if Last>I then A:=Cells[Last-1].Finish
        else Value:=' '+Value;
      end else if Last-I<Col then begin
        A:=B; Value:=DupeString('& ',Col-(Last-I)+Ord(Operation<>3));
      end else if Operation=3 then begin B:=A; Value:=' &'; end
      else begin
        if Operation=7 then Value:='&'+Content(A,B) else Value:='& ';
        A:=B;
      end;
      Edited+=Copy(FSource,Previous+1,A-Previous); Previous:=B;
      if Last=Current then Offset:=Length(Edited)+Ord(Operation in [4,7]);
      Edited+=Value; I:=J+1;
    end;
    Edited+=Copy(FSource,Previous+1,MaxInt);
    Pairs:=AlignmentPairs(Env,A,B);
    if Pairs>0 then begin
      Columns:=Max(1,MaxColumns+IfThen(Operation=5,-1,1));
      NewPairs:=(Columns+1) div 2;
      if (Pairs<NewPairs) or ((Operation=5) and (Pairs=(MaxColumns+1) div 2) and (Pairs>NewPairs)) then begin
        Value:=IntToStr(NewPairs); Inc(Offset,Length(Value)-(B-A));
        Edited:=ReplaceSourceRange(Edited,Env.SourceStart+A,Env.SourceStart+B,Value);
      end;
    end;
  end;
  Commit(Edited,Offset); SetSourceCaret(Offset); Result:=True;
end;
procedure TMathEditor.FocusInsertion(First,After:Integer; Kind:TInsertionTarget);
var I,Target,Start:Integer; N,Arg:TMathNode; SourceIndex:TMathSourceIndex;
begin
  { Prefer a required placeholder over an optional argument. Empty insertion
    fields at the two edges belong to the surrounding expression. }
  Target:=-1; SourceIndex:=TMathSourceIndex.Create(FRoot);
  try
    for I:=0 to FFields.Count-1 do begin
      N:=TMathNode(FFields[I]); Start:=MathSourceOffset(N);
      if (Start<First) or (Start>After) then Continue;
      if Kind=itEquation then begin
        if IsMathField(N) then begin Target:=I; Break; end;
        Continue;
      end;
      Arg:=N.Parent;
      if Kind=itCommand then begin
        while (Arg<>nil) and not (Arg.Kind in [mkOptional,mkCommand,mkFormula]) do Arg:=Arg.Parent;
        if (Arg<>nil) and (Arg.Kind=mkOptional) then begin
          if Target<0 then Target:=I;
          Continue;
        end;
        if not IsEmptyMathArgument(N) and not ((N.Text='') and (N.Parent<>nil) and
          (N.Parent.Parent<>nil) and (N.Parent.Parent.Kind=mkGroup)) then Continue;
      end else if not IsEmptyMathArgument(N) or (Arg=nil) or (Arg.Parent=nil) or
         not (Arg.Parent.Kind in [mkGroup,mkOptional]) then Continue;
      Target:=I; Break;
    end;
  finally SourceIndex.Free; end;
  if Target>=0 then SelectField(Target);
end;
procedure TMathEditor.InsertEquation(const Value:string);
var Offset:Integer; N:TMathNode;
begin
  if not FParagraph or InMath then begin ReplaceSelection(Value); Exit; end;
  N:=CurrentNode; if N=nil then Exit;
  Offset:=MathSourceOffset(N);
  if not FSelected then Inc(Offset,FieldByteOffset(N.Text,FCaret));
  if Value='' then ReplaceSelection('$ $') else ReplaceSelection('$'+Value+'$');
  FocusInsertion(Offset+1,Offset+1+Max(1,Length(Value)),itEquation);
end;
function TMathEditor.SourceFields:TSourceFields;
begin
  if not (FCodeOnly and FPagedEditing) then Exit(nil);
  if FCodeFields=nil then
    try FCodeFields:=TSourceFields.Create(FSource,FRegistry);
    except Exit(nil); end;
  Result:=FCodeFields;
end;
function TMathEditor.SelectionTextState:TTeXTextSelection;
var SourceModel:TSourceFields; A,B:Integer; Ranges:TSourceRanges; Base:TTeXTextStyle;
begin
  if not SelectionRange(A,B) then begin A:=SourceCaret; B:=A; end;
  if FSelectionStyleValid and (FStyleSource=FSource) and
     (FStyleAnchor=A) and (FStyleFocus=B) then Exit(FSelectionStyle);
  EnsureDraft; Base:=InitialTextStyle(FPreamble,FDirectory,FEngine,FRegistry);
  Ranges:=nil; if SelectingTableCells then Ranges:=SelectedSourceRanges;
  SourceModel:=SourceFields;
  if SourceModel<>nil then
    Result:=QueryTextSelectionStyle(SourceModel.Fields,SourceModel.FieldAt(SourceCaret),A,B,Base,FDraft.Styles,FDraft.Context,FDirectory,nil,True)
  else Result:=QueryTextSelectionStyle(FFields,CurrentNode,A,B,Base,FDraft.Styles,FDraft.Context,FDirectory,Ranges);
  FStyleSource:=FSource; FSelectionStyleValid:=True; FStyleAnchor:=A; FStyleFocus:=B;
  FSelectionStyle:=Result;
end;
function TMathEditor.SelectionTextStyle(out Style:TTeXTextStyle):Boolean;
var Selection:TTeXTextSelection;
begin Selection:=SelectionTextState; Style:=Selection.Style; Result:=Selection.Valid; end;
function TMathEditor.TextStyleActive(const Command:string):Boolean;
begin Result:=TextSelectionStyleActive(SelectionTextState,Command); end;
procedure TMathEditor.SetTextFamily(const Command:string);
begin
  case Command of
    '\textrm','\textsf','\texttt':ApplyTextFormat('@family',Command+'{');
  end;
end;
procedure TMathEditor.SetTextSize(const Prefix:string);
begin ApplyTextFormat('@size',Prefix); end;
procedure TMathEditor.ClearTextFormatting;
begin ApplyTextFormat('@all',''); end;
procedure TMathEditor.ToggleComment;
var A,B,NewA,NewB,Position:Integer; N:TMathNode; S,Middle,BeforeText,AfterText:string; WasComment:Boolean;
begin
  N:=CurrentNode; if N=nil then Exit;
  if not SelectionRange(A,B) then begin
    Position:=SourceCaret; A:=Position; B:=Position;
    while (A>0) and not (FSource[A] in [#10,#13]) do Dec(A);
    while (B<Length(FSource)) and not (FSource[B+1] in [#10,#13]) do Inc(B);
    Middle:=ToggleSourceComment(Copy(FSource,A+1,B-A));
    NewA:=EnsureRange(Position+Length(Middle)-(B-A),A,A+Length(Middle));
    { Keep a following block or end-document marker out of a final comment. }
    if (B=Length(FSource)) and (Copy(TrimLeft(Middle),1,1)='%') then Middle:=Middle+LineEnding;
    S:=ReplaceSourceRange(FSource,A,B,Middle);
    Commit(S,NewA);
    NotifySelection; Exit;
  end;
  WasComment:=False;
  if N.Parent<>nil then if N.Parent.Kind=mkComment then begin
    A:=Min(A,MathSourceOffset(N)); B:=Max(B,MathSourceOffset(N)+Length(N.Text)); WasComment:=True;
  end;
  BeforeText:=ProseFragment(FRoot,FSource,0,A); Middle:=ProseFragment(FRoot,FSource,A,B);
  WasComment:=WasComment or (Copy(TrimLeft(Middle),1,1)='%');
  AfterText:=ProseFragment(FRoot,FSource,B,Length(FSource)); Middle:=ToggleSourceComment(Middle);
  if not WasComment then begin
    if (BeforeText<>'') and (BeforeText[Length(BeforeText)]<>#10) then BeforeText:=BeforeText+LineEnding;
    if (Middle<>'') and (Middle[Length(Middle)]<>#10) then Middle:=Middle+LineEnding;
  end;
  S:=BeforeText; NewA:=Length(S); S:=S+Middle; NewB:=Length(S); S:=S+AfterText;
  Commit(S,NewB); SetSourceSelection(NewA,NewB);
  NotifySelection;
end;
procedure TMathEditor.FormatText(const Command:string);
var Category,Prefix:string;
begin
  case Command of
    '\textrm','\textsf','\texttt':Category:='@family';
    '\textbf','\textmd':Category:='@series';
    '\textit','\textsl','\textup','\emph':Category:='@slope';
    else Category:=Command;
  end;
  Prefix:='';
  if (Command<>'\textcolor') and not TextStyleActive(Command) then Prefix:=Command+'{';
  ApplyTextFormat(Category,Prefix,Command);
end;
procedure TMathEditor.ApplyTextFormat(const Category,Prefix:string; const Toggle:string);
var N,Root,Prose:TMathNode; SourceModel:TSourceFields; A,B,NewA,NewB:Integer; S,Middle,Override:string;
    Fields:TList; Selection:TTeXTextSelection;
begin
  if FormatTableSelection(Category,Prefix) then Exit;
  SourceModel:=SourceFields;
  if SourceModel<>nil then begin
    Prose:=SourceModel.Root; N:=SourceModel.FieldAt(SourceCaret);
    if not SelectionTextState.Valid then Exit;
  end else begin
    Prose:=FRoot; N:=CurrentNode; if (N=nil) or InMath or IsCodeField(N) then Exit;
  end;
  if not SelectionRange(A,B) then begin
    if N=nil then Exit;
    A:=MathSourceOffset(N); B:=A+Length(TrimRight(N.Text));
  end;
  if A=B then Exit;
  Middle:=ProseFragment(Prose,FSource,A,B,Category);
  if Middle='' then Exit;
  S:=ProseFragment(Prose,FSource,0,A)+Prefix; NewA:=Length(S);
  S+=Middle; NewB:=Length(S);
  if Prefix<>'' then S+='}';
  S+=ProseFragment(Prose,FSource,B,Length(FSource));
  { A heading or theorem can supply the toggled style through inheritance. }
  Override:='';
  if Prefix='' then case Toggle of
    '\textbf':Override:='\textmd{';
    '\textit','\textsl','\emph':Override:='\textup{';
    '\textsf','\texttt':Override:='\textrm{';
  end;
  if Override<>'' then begin
    Root:=ParseParagraph(S,FRegistry); Fields:=TList.Create;
    try
      MathFields(Root,Fields);
      Selection:=QueryTextSelectionStyle(Fields,nil,NewA,NewB,
        InitialTextStyle(FPreamble,FDirectory,FEngine,FRegistry),FDraft.Styles,FDraft.Context,FDirectory);
      if TextSelectionStyleActive(Selection,Toggle) then begin
        Insert('}',S,NewB+1); Insert(Override,S,NewA+1);
        Inc(NewA,Length(Override)); Inc(NewB,Length(Override));
      end;
    finally Fields.Free; Root.Free; end;
  end;
  CompactProseFormatting(S,NewA,NewB);
  Commit(S,NewB); SetSourceSelection(NewA,NewB);
  NotifySelection;
end;
function TMathEditor.ColorContext:string;
begin
  Result:=FPreamble+FHeadingDeclarations+TeXContextDeclarations(Copy(FSource,1,SourceCaret),True);
end;
procedure TMathEditor.SetTextColor(const Value:string; Named:Boolean);
var Prefix:string;
begin
  Prefix:='';
  if Value<>'' then begin
    Prefix:='\textcolor'; if not Named then Prefix+='[HTML]';
    Prefix+='{'+Value+'}{';
  end;
  ApplyTextFormat('\textcolor',Prefix);
end;
procedure TMathEditor.WrapSelection(const Prefix,Suffix:string);
var A,B:Integer;
begin
  if not SelectionRange(A,B) then begin A:=SourceCaret; B:=A; end;
  WrapSelectionRange(Prefix,Suffix,A,B);
end;
procedure TMathEditor.WrapSelectionRange(const Prefix,Suffix:string; A,B:Integer);
var Caret:Integer; S,Value:string;
begin
  Value:=Prefix+ProseFragment(FRoot,FSource,A,B)+Suffix;
  S:=ReplaceProseRange(FRoot,FSource,A,B,Value,Caret,False);
  A:=Caret-Length(Value)+Length(Prefix); B:=Caret-Length(Suffix);
  CompactProseFormatting(S,A,B);
  Commit(S,A); if B>A then SetSourceSelection(A,B);
end;
{$I matheditorshortcuts.inc}
function TMathEditor.CommandNodeAtCaret:TMathNode;
begin
  Result:=CurrentNode;
  while Result<>nil do begin
    if (Result.Kind in [mkCommand,mkTextCommand,mkFraction,mkRoot,mkIndexedRoot,mkAccent,
      mkBinomial,mkDefinition,mkUnknownCommand,mkGroup]) and (Copy(Result.TeX,1,1)='\') then Exit;
    Result:=Result.Parent;
  end;
end;
function TMathEditor.CurrentCommandName:string;
var N:TMathNode; P:Integer;
begin
  Result:=''; N:=CommandNodeAtCaret;
  if N<>nil then begin P:=1; Result:=ReadBodyCommand(N.TeX,P); end;
end;
function TMathEditor.CurrentCommandPath:string;
begin Result:=CommandPath(CurrentNode); end;
{$I matheditordefinitions.inc}
function TMathEditor.CurrentCommandSource:string;
var N:TMathNode;
begin
  Result:=''; N:=CommandNodeAtCaret; if N<>nil then Result:=N.TeX;
end;
procedure TMathEditor.ReplaceCurrentCommand(const Value:string);
var N:TMathNode; A:Integer; WasNormalizing:Boolean;
begin
  N:=CommandNodeAtCaret; if N=nil then Exit;
  A:=N.SourceStart;
  WasNormalizing:=FNormalizeOptional; FNormalizeOptional:=True; FNormalizeCommandStart:=A;
  try Commit(Copy(FSource,1,A)+Value+Copy(FSource,A+MathSourceLength(N)+1,MaxInt),A+Length(Value));
  finally FNormalizeOptional:=WasNormalizing; FNormalizeCommandStart:=-1; end;
end;
procedure TMathEditor.RenameCommand(const NewName:string);
var N:TMathNode; P,Offset,I:Integer; Value:string;
begin
  Value:=NewName; if Copy(Value,1,1)='\' then Delete(Value,1,1);
  if Value='' then Exit;
  for I:=1 to Length(Value) do if not (Value[I] in ['a'..'z','A'..'Z','@']) then Exit;
  N:=CommandNodeAtCaret;
  if N=nil then Exit;
  P:=1; ReadTeXCommand(N.TeX,P); Offset:=N.SourceStart;
  Commit(Copy(FSource,1,Offset)+'\'+Value+Copy(FSource,Offset+P,MaxInt),Offset+Length(Value)+1);
end;
procedure TMathEditor.InsertAnnotation(const Command,Value:string);
var A,B,I:Integer; N,Body,Child:TMathNode;
begin
  if Value='' then Exit;
  if (Pos('{',Value)>0) or (Pos('}',Value)>0) or (Pos('\',Value)>0) then Exit;
  A:=SourceCaret;
  if (Command='label') or (Command='tag') then
  begin
    N:=ContainingFormula(CurrentNode);
    if N<>nil then
    begin
      Body:=TMathNode(N.Children[0]); B:=MathSourceOffset(N)+N.BodyLength;
      for I:=0 to Body.Children.Count-1 do
      begin
        Child:=TMathNode(Body.Children[I]);
        if (Child.RowBreak or Child.Intertext) and (MathSourceOffset(Child)>=A) then begin B:=MathSourceOffset(Child); Break; end;
      end;
      A:=B;
    end;
  end;
  Commit(Copy(FSource,1,A)+'\'+Command+'{'+Value+'}'+Copy(FSource,A+1,MaxInt),A+Length(Command)+Length(Value)+3);
end;
procedure TMathEditor.LabelNames(Dest:TStrings);
begin PreviewContext.LabelNames(Dest); end;
procedure TMathEditor.TheoremNames(Dest:TStrings);
begin PreviewContext.TheoremNames(Dest); end;
procedure TMathEditor.HeadingNames(Dest:TStrings);
begin LoadRegistry; FRegistry.HeadingNames(Dest); end;
procedure TMathEditor.CitationNames(Dest:TStrings);
begin BibliographyKeys(PreviewContext.Source,FDirectory,Dest); end;
function TMathEditor.EditReferenceAt(X,Y:Integer):Boolean;
var Index,P:Integer; Space:Boolean; Cmd:string;
begin
  Result:=False; Index:=ClickableFieldAt(X,Y,Space);
  if (Index<0) or Space then Exit;
  P:=1; Cmd:=ReadTeXCommand(TMathNode(FFields[Index]).Text,P);
  if (Cmd='includegraphics') or (Cmd='includepdf') or IsTeXInputCommand(Cmd) then Exit;
  { Resolve the rendered reference rather than the caret at its right edge. }
  FActive:=Index; FCaret:=0; FSelected:=False; FSelectionAnchor:=-1; FSelectionFocus:=-1;
  EditAnnotation; Result:=True;
end;
function TMathEditor.ClickableFieldAt(X,Y:Integer; out Space:Boolean):Integer;
var Regions:TDraftRegions; I,P:Integer; N:TMathNode; Cmd,Units:string;
    SpaceWidth:Double; R:TRect;
begin
  Result:=-1; Space:=False;
  EnsureDraft; Regions:=FDraft.Regions;
  Dec(X,ImageLeft); Dec(Y,ImageTop);
  for I:=0 to High(Regions) do begin
    R:=Regions[I].Bounds;
    if not PtInRect(R,Point(X,Y)) then Continue;
    N:=FDraft.FieldLookup.Find(Regions[I].ID); if (N=nil) or IsCodeField(N) then Continue;
    Space:=(N.Kind=mkCommand) and (ReadMathSpace(N.TeX,SpaceWidth,Units) or ReadVerticalSpace(N.TeX,SpaceWidth,Units));
    P:=1; Cmd:=ReadTeXCommand(N.Text,P);
    Space:=Space or (Cmd='indent') or (Cmd='noindent');
    if Space or IsTeXInputCommand(Cmd) or IsLabelReference(Cmd) or IsCitationCommand(Cmd) or
      (Cmd='includegraphics') or (Cmd='includepdf') then Exit(FFields.IndexOf(N));
  end;
end;
function TMathEditor.EditInputAt(X,Y:Integer):Boolean;
var Index,P,A:Integer; Space:Boolean; N:TMathNode; Command,Value:string; D:TOpenDialog; Spec:TTeXInputSpec;
begin
  Result:=False; Index:=ClickableFieldAt(X,Y,Space); if (Index<0) or Space then Exit;
  N:=TMathNode(FFields[Index]); P:=1; Command:=ReadTeXCommand(N.Text,P);
  if not IsTeXInputCommand(Command) then Exit;
  Result:=True; D:=TOpenDialog.Create(Self);
  try
    D.Filter:='TeX files|*.tex;*.sty|All files|*'; D.InitialDir:=FDirectory;
    if not D.Execute then Exit;
    Spec:=ReadTeXInput(N.Text,Command,P);
    Value:=Spec.WithTarget(N.Text,D.FileName,FDirectory);
    A:=MathSourceOffset(N); Commit(ReplaceSourceRange(FSource,A,A+MathSourceLength(N),Value),A+Length(Value));
  finally D.Free; end;
end;
function TMathEditor.RuleAt(X,Y:Integer):TMathNode;
var Region:TDraftRegion; R:TRect; Rule:TTeXRule;
  function Find(Node:TMathNode; ID:Integer):TMathNode;
  var I:Integer; Child:TMathNode;
  begin
    Result:=nil; if Node=nil then Exit; if Node.ID=ID then Exit(Node);
    for I:=Node.Children.Count-1 downto 0 do begin
      Child:=TMathNode(Node.Children[I]); if Child.ID<=ID then Exit(Find(Child,ID));
    end;
  end;
begin
  EnsureDraft; Result:=nil; Dec(X,ImageLeft); Dec(Y,ImageTop);
  for Region in FDraft.Regions do begin
    R:=Region.Bounds; InflateRect(R,0,4); if not PtInRect(R,Point(X,Y)) then Continue;
    Result:=Find(FRoot,Region.ID);
    if (Result<>nil) and (Result.Kind=mkCommand) and ReadTeXRule(Result.TeX,Rule) then Exit;
  end;
  Result:=nil;
end;
function TMathEditor.EditSpaceAt(X,Y:Integer):Boolean;
var Index,A:Integer; N:TMathNode; Value,Tail:string; Space:Boolean;
begin
  N:=RuleAt(X,Y); Result:=N<>nil;
  if Result then begin Value:=N.TeX; if not EditRuleDialog(Self,Value) then Exit; end
  else begin
    Index:=ClickableFieldAt(X,Y,Space); Result:=(Index>=0) and Space;
    if not Result then Exit;
    N:=TMathNode(FFields[Index]); Value:=N.TeX;
    if (Value='\indent') or (Value='\noindent') then begin
      if not EditIndentDialog(Self,Value) then Exit;
    end else if not EditMathSpaceDialog(Self,Value) then Exit;
  end;
  A:=N.SourceStart; Tail:=Copy(FSource,A+MathSourceLength(N)+1,MaxInt);
  { A named control word must stay separate from a following letter. }
  if (Value<>'') and (Tail<>'') and (Value[Length(Value)] in ['a'..'z','A'..'Z','@']) and
     (Tail[1] in ['a'..'z','A'..'Z','@']) then Value:=Value+' ';
  Commit(Copy(FSource,1,A)+Value+Tail,A+Length(Value));
end;
procedure TMathEditor.EditAnnotation;
var N:TMathNode; P,A,B:Integer; Cmd,Value,Replacement,Modifier:string; D:TForm; Choices:TComboBox; Button:TButton;
    Citation:TCitationSource; PreNote,PostNote:TEdit; CaptionLabel:TLabel; RangeEnd:TComboBox; LastValue:string; IsRange:Boolean;
  procedure FieldCaption(const Text:string; Y:Integer);
  begin
    CaptionLabel:=TLabel.Create(D); CaptionLabel.Parent:=D; CaptionLabel.SetBounds(16,Y,328,20); CaptionLabel.Caption:=Text;
  end;
begin
  N:=CurrentNode;
  while N<>nil do begin
    P:=1; Cmd:=ReadTeXCommand(N.Text,P);
    if (Cmd='label') or (Cmd='tag') or IsLabelReference(Cmd) or IsCitationCommand(Cmd) then Break;
    N:=N.Parent;
  end;
  if N=nil then begin MessageDlg('Edit reference','Click a label, tag, reference, or bibliography citation first.',mtInformation,[mbOK],0); Exit; end;
  P:=Length(Cmd)+2;
  Modifier:=''; if Copy(N.TeX,P,1)='*' then begin Inc(P); Modifier:='*'; end;
  if Cmd='label' then begin
    A:=P; ReadTeXGroup(N.TeX,P,'[',']'); Modifier:=Modifier+Copy(N.TeX,A,P-A);
  end;
  Value:=ReadTeXGroup(N.TeX,P,'{','}');
  IsRange:=rfRange in ReferenceFlags(Cmd);
  LastValue:=''; if IsRange then LastValue:=ReadTeXGroup(N.TeX,P,'{','}');
  if IsCitationCommand(Cmd) then begin
    if not ReadCitation(N.TeX,Citation) then Exit;
    D:=TForm.CreateNew(Self); D.Caption:='Bibliography citation'; D.Position:=poMainFormCenter;
    D.BorderStyle:=bsDialog; D.ClientWidth:=400; D.ClientHeight:=246;
    try
      FieldCaption('Entry keys (separate multiple keys with commas)',12);
      Choices:=TComboBox.Create(D); Choices.Name:='CitationKeys'; Choices.Parent:=D; Choices.SetBounds(16,34,368,28);
      CitationNames(Choices.Items); Choices.Text:=Citation.Keys;
      FieldCaption('Before citation',76);
      PreNote:=TEdit.Create(D); PreNote.Name:='PreNote'; PreNote.Parent:=D; PreNote.SetBounds(16,98,368,28); PreNote.Text:=Citation.PreNote;
      FieldCaption('After citation / page numbers',140);
      PostNote:=TEdit.Create(D); PostNote.Name:='PostNote'; PostNote.Parent:=D; PostNote.SetBounds(16,162,368,28); PostNote.Text:=Citation.PostNote;
      Button:=TButton.Create(D); Button.Parent:=D; Button.SetBounds(210,206,80,30); Button.Caption:='Apply'; Button.Default:=True; Button.ModalResult:=mrOK;
      Button:=TButton.Create(D); Button.Parent:=D; Button.SetBounds(300,206,80,30); Button.Caption:='Cancel'; Button.Cancel:=True; Button.ModalResult:=mrCancel;
      ApplyTheme(D); if D.ShowModal<>mrOK then Exit;
      Citation.Keys:=Trim(Choices.Text); Citation.PreNote:=PreNote.Text; Citation.PostNote:=PostNote.Text;
      Value:=Citation.Keys;
      if (Pos('}',Value)>0) or (Pos('{',Value)>0) or (Pos(']',Citation.PreNote)>0) or (Pos(']',Citation.PostNote)>0) then Exit;
      Replacement:=''; if Value<>'' then Replacement:=CitationSource(Citation);
    finally D.Free; end;
  end else if IsLabelReference(Cmd) then begin
    D:=TForm.CreateNew(Self); D.Caption:='Reference target'; D.Position:=poMainFormCenter;
    D.BorderStyle:=bsDialog; D.ClientWidth:=360; D.ClientHeight:=110;
    try
      Choices:=TComboBox.Create(D); Choices.Parent:=D; Choices.SetBounds(16,16,328,28);
      LabelNames(Choices.Items); Choices.Text:=Value;
      RangeEnd:=nil;
      if IsRange then begin
        D.ClientHeight:=158; RangeEnd:=TComboBox.Create(D); RangeEnd.Parent:=D;
        RangeEnd.SetBounds(16,64,328,28); RangeEnd.Items.Assign(Choices.Items); RangeEnd.Text:=LastValue;
      end;
      Button:=TButton.Create(D); Button.Parent:=D; Button.SetBounds(170,64,80,30); Button.Caption:='Apply'; Button.Default:=True; Button.ModalResult:=mrOK;
      if RangeEnd<>nil then Button.Top:=112;
      Button:=TButton.Create(D); Button.Parent:=D; Button.SetBounds(260,64,80,30); Button.Caption:='Cancel'; Button.Cancel:=True; Button.ModalResult:=mrCancel;
      if RangeEnd<>nil then Button.Top:=112;
      ApplyTheme(D); if D.ShowModal<>mrOK then Exit; Value:=Choices.Text;
      if RangeEnd<>nil then LastValue:=RangeEnd.Text;
    finally D.Free; end;
  end else if not InputQuery('Edit '+Cmd,'Value (empty removes the command):',Value) then Exit;
  if (Pos('{',Value+LastValue)>0) or (Pos('}',Value+LastValue)>0) then Exit;
  A:=N.SourceStart; B:=A+MathSourceLength(N);
  if not IsCitationCommand(Cmd) then begin Replacement:=''; if Value<>'' then Replacement:='\'+Cmd+Modifier+'{'+Value+'}'; end;
  if (Replacement<>'') and IsRange then Replacement:=Replacement+'{'+LastValue+'}';
  Commit(ReplaceSourceRange(FSource,A,B,Replacement),A+Length(Replacement));
end;
procedure TMathEditor.EditTheoremTitle;
var N,Option:TMathNode; I,J,A:Integer;
begin
  N:=CurrentNode;
  while (N<>nil) and (N.Kind<>mkEnvironment) do N:=N.Parent;
  if N=nil then Exit;
  for I:=0 to N.Children.Count-1 do begin
    Option:=TMathNode(N.Children[I]);
    if (Option.Kind=mkOptional) and (Option.Children.Count>0) then begin
      Option:=TMathNode(Option.Children[0]); A:=MathSourceOffset(Option);
      SetSourceSelection(A,A+MathSourceLength(Option));
      for J:=0 to FFields.Count-1 do if TMathNode(FFields[J])=Option then begin FActive:=J; FCaret:=UTF8Length(Option.Text); Break; end;
      Invalidate; Exit;
    end;
  end;
end;
procedure TMathEditor.SetHeading(const Command:string);
var N:TMathNode; Prefix,Suffix,S:string; A,B,Start,Offset:Integer;
  function Heading(Node:TMathNode):TMathNode;
  var I,L,R,P:Integer; Name:string;
  begin
    Result:=nil;
    P:=1; Name:=ReadTeXCommand(Node.Prefix,P);
    if (Node.Kind=mkGroup) and (SectionIndex(Name)>=0) then begin
      L:=Node.SourceStart; R:=L+MathSourceLength(Node);
      if (Offset>=L) and (Offset<=R) then Exit(Node);
    end;
    for I:=0 to Node.Children.Count-1 do begin
      Result:=Heading(TMathNode(Node.Children[I])); if Result<>nil then Exit;
    end;
  end;
begin
  Offset:=SourceCaret; N:=Heading(FRoot);
  if InMath and (N=nil) then Exit;
  Prefix:=Command+'{'; Suffix:='}'; if Command='' then begin Prefix:=''; Suffix:=''; end;

  if (Command<>'') and SelectionRange(A,B) then begin
   Commit(Copy(FSource,1,A)+Prefix+Copy(FSource,A+1,B-A)+Suffix+Copy(FSource,B+1,MaxInt),A+Length(Prefix)); Exit;
  end;
  if N<>nil then begin
    Start:=N.SourceStart;
    S:=N.BodySource(FSource);
   Commit(Copy(FSource,1,Start)+Prefix+S+Suffix+Copy(FSource,Start+MathSourceLength(N)+1,MaxInt),
      Start+Length(Prefix)+EnsureRange(Offset-Start-Length(N.Prefix),0,Length(S))); Exit;
  end;
  if Command<>'' then Commit(Prefix+Trim(FSource)+Suffix,Length(Prefix));
end;
function TMathEditor.NormalizeDiagramEdit(const Value:string; var Caret:Integer):string;
var N:TMathNode; Model:TCommutativeDiagram; Field:TCommutativeField; A,B,Start,Tail,EndAt:Integer;
begin
  Result:=Value; N:=CurrentNode;
  if (N=nil) or IsCodeField(N) then Exit;
  while (N<>nil) and (N.DiagramField<0) do N:=N.Parent;
  if (N=nil) or (N.Parent=nil) or (N.Parent.Kind<>mkDiagram) then Exit;
  Start:=MathSourceOffset(N.Parent)-Length(N.Parent.Prefix); Model:=TCommutativeDiagram.Create;
  try
    { ApplyField may already have changed the live tree. Use the committed
      source to identify the original unbraced XY-pic label token. }
    if not Model.Load(Copy(FSource,Start+1,MaxInt)) or (Model.PackageName<>'xy') or (N.DiagramField>=Length(Model.Fields)) then Exit;
    Field:=Model.Fields[N.DiagramField];
    if (Field.Kind<>cfLabel) or ((Field.First>0) and (Model.Source[Field.First]='{')) then Exit;
    A:=Start+Field.First; B:=Start+Field.Last; Tail:=Length(FSource)-B; EndAt:=Length(Value)-Tail;
    if (EndAt<A) or (Copy(Value,1,A)<>Copy(FSource,1,A)) or (Copy(Value,EndAt+1,MaxInt)<>Copy(FSource,B+1,MaxInt)) then Exit;
    Result:=Copy(Value,1,A)+'{'+Copy(Value,A+1,EndAt-A)+'}'+Copy(Value,EndAt+1,MaxInt);
    if Caret>=A then Inc(Caret); if Caret>EndAt+1 then Inc(Caret);
  finally Model.Free; end;
end;
procedure TMathEditor.Commit(const AValue:string; Caret:Integer; WordEdit:Boolean);
var I,A,B,Distance,BestDistance,DesiredDepth,Depth,BestDepth,OldOffset,EndAt,ResumeCaret:Integer; N:TMathNode; SourceChanged:Boolean; Value,HistorySource:string; SourceIndex:TMathSourceIndex;
  function ScriptDepth(Node:TMathNode):Integer;
  begin
    Result:=0;
    while Node<>nil do
    begin
      if (Node.Kind=mkGroup) and (Node.Prefix<>'') and (Node.Prefix[1] in ['^','_']) then Inc(Result);
      Node:=Node.Parent;
    end;
  end;
begin
  Value:=AValue;
  if Value<>FSource then Value:=NormalizeDiagramEdit(Value,Caret);
  if not FFinishingDefinition then begin
    if Value<>FSource then BeginDefinitionEdit;
    if FDefinitionStart>=0 then begin
      EndAt:=FDefinitionStart+1;
      if not ReadTeXDefinition(Value,EndAt) then FDefinitionStart:=-1
      else if (Caret<FDefinitionStart) or (Caret>=EndAt-1) then Value:=CompleteDefinition(Value,Caret);
    end;
  end;
  DesiredDepth:=ScriptDepth(CurrentNode); BestDepth:=MaxInt;
  if WordEdit then OldOffset:=FEditCaretBefore else OldOffset:=SourceCaret;
  HistorySource:=FSource;
  if FOptionalTransient and not FMaterializingOptional then begin HistorySource:=FOptionalBefore; OldOffset:=FOptionalBeforeCaret; end;
  SourceChanged:=Value<>FSource;
  if SourceChanged and not FFormattingSource and not FCodeOnly and
    not IsCodeField(CurrentNode) and not IsVerbatimField(CurrentNode) then FVisualSourceDirty:=True;
  ResumeCaret:=-1;
  if SourceChanged then
  begin
    if (FInlineSourceA>=0) and (OldOffset>=FInlineSourceA) and (OldOffset<=FInlineSourceB) then Inc(FInlineSourceB,Length(Value)-Length(FSource));
    FEditCaretBefore:=OldOffset;
    { The host owns document history. Do not retain a second copy per card. }
    FSource:=Value;
    if WordEdit and (Value=AValue) then SourceTreeChanged(peWord) else ParseSource(True);
    FOptionalResumeOffset:=-1;
    if FNormalizeOptional and not FFallback and OmitDefaultArgument(FRoot,Caret,ResumeCaret,FNormalizeCommandStart) then begin
      FSource:=FRoot.TeX; ParseSource;
    end;
    if not FMaterializingOptional then begin
      if not FFormattingSource and not Assigned(FUndoRequested) and (FSource<>HistorySource) then begin
        if FLocalDocument=nil then begin
          FLocalDocument:=TTeXDocument.Create;
          FLocalDocument.Blocks.Add('');
        end;
        FLocalDocument.Blocks[0]:=HistorySource;
        FLocalDocument.History.Remember(FLocalDocument,0,OldOffset);
        FLocalDocument.Blocks[0]:='';
      end;
      FOptionalTransient:=False; FOptionalBefore:='';
    end;
  end;
  SourceIndex:=TMathSourceIndex.Create(FRoot);
  try
  FCaret:=0; BestDistance:=MaxInt;
  for I:=0 to FFields.Count-1 do
  begin
    N:=TMathNode(FFields[I]); A:=MathSourceOffset(N); B:=A+Length(N.Text);
    if (N.Parent<>nil) and N.Parent.SourceEditing and (Caret>=A) and (Caret<=B) then begin
      FActive:=I; FCaret:=FieldCharOffset(N.Text,Caret-A); Break;
    end;
    Distance:=Max(A-Caret,Max(Caret-B,0));
    Depth:=Abs(ScriptDepth(N)-DesiredDepth);
    if (Distance<BestDistance) or ((Distance=BestDistance) and ((Depth<BestDepth) or
       ((Depth=BestDepth) and (A<Caret) and (Caret>=OldOffset)))) then
    begin
      BestDistance:=Distance; BestDepth:=Depth; FActive:=I;
      FCaret:=FieldCharOffset(N.Text,Caret-A);
    end;
  end;
  N:=CurrentNode;
  if (N<>nil) and (N.Kind in [mkCommand,mkTextCommand]) and (FCaret>0) then FCaret:=UTF8Length(N.Text);
  SnapProseCaret(1);
  if ResumeCaret>=0 then begin FOptionalResumeOffset:=SourceCaret; FOptionalResumeCaret:=ResumeCaret; end;
  FSelectionAnchor:=-1; FSelectionFocus:=-1; FSelected:=False; Invalidate;
  finally SourceIndex.Free; end;
  if SourceChanged then begin TrackEmptyScript; if not FMaterializingOptional then NotifyChange; end;
end;
procedure TMathEditor.ApplyField(const Value:string; Caret:Integer);
var N,FormulaNode:TMathNode; S:string; Offset,Start,Finish:Integer; MathInput:Boolean;
  function PlainWord(const Text:string):Boolean;
  var I:Integer;
  begin
    I:=1;
    while (I<=Length(Text)) and (Text[I] in ['a'..'z','A'..'Z','0'..'9',#128..#255]) do Inc(I);
    Result:=(I>1) and ((I>Length(Text)) or ((I=Length(Text)) and (Text[I]=' ')));
  end;
begin
  N:=CurrentNode; if N=nil then Exit;
  if N.DefinitionArgument>=0 then begin SetDefinitionArgumentDefault(N.DefinitionArgument,Value,Caret); Exit; end;
  Offset:=FieldByteOffset(Value,Caret);
  Start:=MathSourceOffset(N); Finish:=Start+Length(N.Text);
  { Replacing a single top-level word with the same boundary leaves the
    parser's fields intact, including the formulas elsewhere in the paragraph. }
  if PlainParagraph and (N.Kind=mkProse) and (N.Parent=FRoot) and
     (N.Prefix='') and (N.Suffix='') and (N.Children.Count=0) and
     PlainWord(N.Text) and PlainWord(Value) and
     ((N.Text[Length(N.Text)]=' ')=(Value[Length(Value)]=' ')) then begin
    S:=ReplaceSourceRange(FSource,Start,Finish,Value);
    FEditCaretBefore:=Start+FieldByteOffset(N.Text,FCaret);
    N.Text:=Value;
    Commit(S,Start+Offset,True); Exit;
  end;
  MathInput:=InMath and not InTextArgument and not IsLabelField(N) and not IsCodeField(N);
  S:=Value;
  if MathInput then begin
    S:=TextToTeX(Value);
    if Offset=Length(Value) then Offset:=Length(S)
    else Offset:=Length(TextToTeX(Copy(Value,1,Offset)));
  end;
  { Splice this field into the original bytes. Keeping the old tree intact
    preserves the pre-edit caret and the token boundaries used for reflow. }
  if (N.Parent<>nil) and ((N.Parent.Kind=mkCommand) or
      ((N.Parent.Kind=mkGroup) and ((N.Parent.Prefix='^') or (N.Parent.Prefix='_')))) then begin
    S:='{'+S+'}'; Inc(Offset);
  end else if (N.Parent<>nil) and (N.Parent.Kind=mkOptional) and (N.Parent.Children.Count=1) and
     not (N.Parent is TDelimitedArgument) and (N.Parent.Parent<>nil) and (N.Parent.Parent.Kind=mkEnvironment) then begin
    Start:=N.Parent.SourceStart; Finish:=Start+MathSourceLength(N.Parent);
    if S<>'' then begin S:='['+S+']'; Inc(Offset); end;
  end;
  if S='' then begin
    FormulaNode:=ContainingFormula(N);
    if (FormulaNode<>nil) and (FormulaNode.Prefix='$') and (FormulaNode.Suffix='$') and
       (FormulaNode.BodyLength=Finish-Start) then S:=' ';
  end;
  Commit(ReplaceSourceRange(FSource,Start,Finish,S),Start+Offset);
end;
function TMathEditor.ActivateOptionalArgument:Boolean;
var N:TMathNode; Offset,Resume,First:Integer; Value,Opening,Closing:string; WasNormalizing:Boolean;
begin
  N:=MissingOptionalArgument(CurrentNode); Result:=N<>nil; if not Result then Exit;
  Offset:=MathSourceOffset(N); Value:=N.Text; if Value='\NoValue' then Value:='';
  Opening:='['; Closing:=']';
  if N is TDelimitedArgument then begin
    Opening:=TDelimitedArgument(N).Opening; Closing:=TDelimitedArgument(N).Closing;
    if EndsTeXControlWord(Opening) then Opening:=Opening+' ';
  end;
  First:=Offset+Length(Opening);
  Resume:=-1; if SourceCaret=FOptionalResumeOffset then Resume:=FOptionalResumeCaret;
  WasNormalizing:=FNormalizeOptional; FNormalizeOptional:=False;
  FOptionalCommandStart:=MathSourceOffset(N.Parent)-Length(N.Parent.Prefix);
  FOptionalArgumentIndex:=N.Parent.Children.IndexOf(N);
  if N.OptionalDefault then begin
    FOptionalBefore:=FSource; FOptionalBeforeCaret:=SourceCaret;
    FOptionalTransient:=True; FMaterializingOptional:=True;
  end;
  try
    Commit(Copy(FSource,1,Offset)+Opening+Value+Closing+Copy(FSource,Offset+1,MaxInt),First+IfThen(Resume<0,Length(Value),Resume));
    if Resume<0 then SetSourceSelection(First,First+Length(Value));
  finally FNormalizeOptional:=WasNormalizing; FMaterializingOptional:=False; end;
  NotifySelection;
end;
procedure TMathEditor.FinishOptionalEdit;
var Position,Resume,Anchor,Focus,CommandStart:Integer; Value:string; Silent,Removed:Boolean;
    Argument,Protected:TMathNode;
  function EditedArgument(Node:TMathNode):TMathNode;
  var J:Integer;
  begin
    Result:=nil;
    if (Node.Kind in [mkCommand,mkEnvironment]) and (Node.SourceStart=CommandStart) then begin
      if FOptionalArgumentIndex<Node.Children.Count then Result:=TMathNode(Node.Children[FOptionalArgumentIndex]); Exit;
    end;
    for J:=0 to Node.Children.Count-1 do begin Result:=EditedArgument(TMathNode(Node.Children[J])); if Result<>nil then Exit; end;
  end;
begin
  if FMaterializingOptional or (FOptionalCommandStart<0) or (FRoot=nil) then Exit;
  CommandStart:=FOptionalCommandStart; FOptionalCommandStart:=-1;
  Argument:=EditedArgument(FRoot);
  if not SuppliedDefault(Argument) or (ArgumentContent(Argument)<>Argument.Text) then Exit;
  { Keep the argument being entered. Removing its brackets would discard
    the click position, and earlier optional slots may depend on it. }
  Protected:=CurrentNode; while (Protected<>nil) and (Protected.Kind<>mkOptional) do Protected:=Protected.Parent;
  if (Protected=Argument) or ((Protected<>nil) and not Protected.OptionalDefault) then Protected:=nil;
  if Protected<>nil then Protected.OptionalDefault:=False;
  Position:=SourceCaret; Anchor:=FSelectionAnchor; Focus:=FSelectionFocus;
  try Removed:=OmitDefaultArgument(FRoot,Position,Resume,CommandStart,@Anchor,@Focus);
  finally if Protected<>nil then Protected.OptionalDefault:=True; end;
  if not Removed then Exit;
  Value:=FRoot.TeX; Silent:=FOptionalTransient and (Value=FOptionalBefore);
  { The omitted field has been freed. Restore the old fields before Commit
    reads their caret and history, then let it parse the normalized source. }
  ParseSource;
  FMaterializingOptional:=Silent;
  try Commit(Value,Position); finally FMaterializingOptional:=False; end;
  FOptionalTransient:=False; FOptionalBefore:=''; FOptionalResumeOffset:=-1;
  FSelectionAnchor:=Anchor; FSelectionFocus:=Focus; Invalidate;
end;
procedure TMathEditor.SetFieldText(const Value:string);
var WasNormalizing:Boolean;
begin
  WasNormalizing:=FNormalizeOptional; FNormalizeOptional:=True;
  try ApplyField(Value,UTF8Length(Value)); finally FNormalizeOptional:=WasNormalizing; end;
end;
procedure TMathEditor.ReplaceSelection(const Value:string);
var N:TMathNode; S,V,Closing,Command:string; A,B,Advance,ReplacementLength,P,Q:Integer;
begin
  if ReplaceTableSelection(Value) then Exit;
  N:=CurrentNode; if N=nil then Exit;
  if InMath and not InTextArgument and not FSelected and not SelectionRange(A,B) then begin
    if AtScriptBoundary(A) then begin SetSourceCaret(A); N:=CurrentNode; end;
  end;
  Closing:=MatchingRight(Value); V:=Value;
  if Closing<>'' then begin
    if (V<>'') and (V[Length(V)] in ['a'..'z','A'..'Z']) then V:=V+' ';
    if Closing[Length(Closing)] in ['a'..'z','A'..'Z'] then Closing:=Closing+' ';
  end;
  if SelectionRange(A,B) then
  begin
    if (N.Parent<>nil) and (N.Parent.Kind=mkOptional) and (N.Parent.Parent<>nil) and
      (N.Parent.Parent.Kind=mkEnvironment) and (A>=MathSourceOffset(N)) and (B<=MathSourceOffset(N)+Length(N.Text)) then begin
      A:=A-MathSourceOffset(N); B:=B-MathSourceOffset(N);
      S:=Copy(N.Text,1,A)+Value+Copy(N.Text,B+1,MaxInt); ApplyField(S,FieldCharOffset(S,A+Length(Value))); Exit;
    end;
    if (Closing<>'') or (Value='{') then
    begin
      SelectedFormula(FRoot,A,B);
      if Closing='' then Closing:='}';
      S:=V+ProseFragment(FRoot,FSource,A,B)+Closing;
      ReplacementLength:=Length(S);
      S:=ReplaceProseRange(FRoot,FSource,A,B,S,Advance,False);
      Advance:=Advance-ReplacementLength+Length(V); B:=Advance;
      CompactProseFormatting(S,Advance,B); Commit(S,Advance);
    end
    else begin
      S:=ReplaceProseRange(FRoot,FSource,A,B,Value,Advance); Commit(S,Advance);
    end;
    Exit;
  end;
  if FSelected and InMath and not InTextArgument and ((Value='{') or (Closing<>'')) then
  begin
    A:=MathSourceOffset(N); B:=A+Length(N.Text);
    if Closing='' then Closing:='}';
   Commit(Copy(FSource,1,A)+V+N.Text+Closing+Copy(FSource,B+1,MaxInt),A+Length(V)); Exit;
  end;
  if Closing<>'' then
  begin
    A:=SourceCaret;
   Commit(Copy(FSource,1,A)+V+Closing+Copy(FSource,A+1,MaxInt),A+Length(V)); Exit;
  end;
  if InsertScript(Value) then Exit;
  { An ordinary keystroke is an insertion, never a command-name edit. A
    following script remains attached to the enlarged base group. }
  if InMath and not InTextArgument and not FSelected and (Value<>'') then begin
    A:=SourceCaret; P:=A;
    while (P>0) and (FSource[P] in ['a'..'z','A'..'Z','@']) do Dec(P);
    if (P>0) and (P<A) and (FSource[P]='\') then begin
      Command:=Copy(FSource,P,A-P+1); Q:=A+1; SkipTeXSpace(FSource,Q);
      V:=TextToTeX(Value);
      if (Q<=Length(FSource)) and (FSource[Q] in ['_','^']) then begin
        S:='{'+Command+' '+V+'}'; Advance:=P-1+Length(S)-1;
      end else begin S:=Command+' '+V; Advance:=P-1+Length(S); end;
    Commit(Copy(FSource,1,P-1)+S+Copy(FSource,A+1,MaxInt),Advance); Exit;
    end;
  end;
  V:=Value; Advance:=UTF8Length(V);
  if InMath and not InTextArgument and (V='{') then begin V:='{}'; Advance:=1; end;
  A:=FCaret; if FSelected then begin S:=''; A:=0; end else S:=N.Text;
  if (N.Kind in [mkTextCommand,mkCommand]) and not FSelected and (A=UTF8Length(S)) and
     (S<>'') and (S[Length(S)] in ['a'..'z','A'..'Z','@']) then
  begin
    if InMath then begin S:=S+' '; Inc(A); end
    else begin S:=S+'{}'; Inc(A,2); end;
  end;
  S:=UTF8Copy(S,1,A)+V+UTF8Copy(S,A+1,MaxInt);
  ApplyField(S,A+Advance);
end;
procedure TMathEditor.InsertTeX(const Value:string);
begin if InMath then ReplaceSelection(Value) else InsertEquation(Value); end;
procedure TMathEditor.InsertCommand(const Value:string);
const Delimiters='|!+/:;?=@,-';
var N:TMathNode; I,Offset,A,B,Slot:Integer; TextValue,Environment,Prefix,Delimiter:string; ControlWord:Boolean;
begin
  N:=CurrentNode; if N=nil then Exit;
  if Copy(Value,1,7)='\begin{' then begin
    I:=7; Environment:=ReadTeXGroup(Value,I,'{','}');
    if (Environment<>'') and (I=Length(Value)+1) and (Value[I-1]='}') and
      (Pos('{',Environment)=0) and (Pos('\',Environment)=0) then begin
      WrapSelection(Value+EnvironmentArguments(Environment)+LineEnding,LineEnding+'\end{'+Environment+'}'); Exit;
    end;
  end;
  I:=1; TextValue:=ReadBodyCommand(Value,I);
  if IsInlineLiteral(TextValue) then begin
    SkipInlineOptions(Value,TextValue,I);
    Prefix:=Copy(Value,1,I-1);
    if (TextValue='mintinline') and (Copy(Prefix,I-1,1)<>'}') then Prefix:=Prefix+'{text}';
    if I>Length(Value) then begin
      Delimiter:='|';
      if SelectionRange(A,B) then begin
        TextValue:=Copy(FSource,A+1,B-A);
        for I:=1 to Length(Delimiters) do
          if Pos(Delimiters[I],TextValue)=0 then begin Delimiter:=Delimiters[I]; Break; end;
      end;
      WrapSelection(Prefix+Delimiter,Delimiter); Exit;
    end;
    if (UTF8CodepointSize(PChar(Value)+I-1)=Length(Value)-I+1) and not (Value[I] in [' ',#9,#10,#13]) then begin
      Delimiter:=Copy(Value,I,MaxInt);
      if ((TextValue='lstinline') or (TextValue='mintinline')) and (Value[I]='{') then WrapSelection(Prefix+'{','}')
      else WrapSelection(Prefix+Delimiter,Delimiter);
      Exit;
    end;
  end;
  if MatchingRight(Trim(Value))<>'' then begin ReplaceSelection(Trim(Value)); Exit; end;
  TextValue:=Value; ControlWord:=(Length(Value)>1) and (Value[1]='\');
  for I:=2 to Length(Value) do
    if not (Value[I] in ['a'..'z','A'..'Z','@']) then ControlWord:=False;
  Slot:=0;
  if ControlWord then begin
    TextValue:=MacroTemplate(Value,@Slot);
    if TextValue=Value then TextValue:=TextValue+ControlWordSuffix(Value);
  end;
  if Slot=0 then Slot:=Pos('{}',TextValue);
  if (Slot>0) and SelectionRange(A,B) then begin
    WrapSelection(Copy(TextValue,1,Slot),Copy(TextValue,Slot+1,MaxInt)); Exit;
  end;
  if (Slot>0) and FSelected and (N.Text<>'') then begin
    SetSourceSelection(MathSourceOffset(N),MathSourceOffset(N)+Length(N.Text));
    WrapSelection(Copy(TextValue,1,Slot),Copy(TextValue,Slot+1,MaxInt)); Exit;
  end;
  Offset:=MathSourceOffset(N);
  if not FSelected then Inc(Offset,FieldByteOffset(N.Text,FCaret));
  ReplaceSelection(TextValue);
  if (Slot=0) and (Pos('[',TextValue)=0) then Exit;
  FocusInsertion(Offset+1,Offset+Length(TextValue)-1,itCommand);
end;
procedure TMathEditor.InsertStructure(Kind:TMathKind);
var S,V:string; N:TMathNode; StartOffset,EndOffset:Integer;
begin
  S:=MathTemplate(Kind); N:=CurrentNode;
  if N=nil then Exit;
  StartOffset:=MathSourceOffset(N);
  if not FSelected then Inc(StartOffset,FieldByteOffset(N.Text,FCaret));
  if FSelected then V:=N.Text else V:='';
  if (V<>'') and (Pos('{}',S)>0) then Insert(V,S,Pos('{}',S)+1);
  EndOffset:=StartOffset+Length(S);
  if not InMath then Inc(EndOffset,2);
  if InMath then ReplaceSelection(S) else InsertEquation(S);
  FocusInsertion(StartOffset,EndOffset,itStructure);
  FSelected:=True;
end;
procedure TMathEditor.StepLocalHistory(Undoing:Boolean);
var Index,Offset:Integer;
begin
  if (FLocalDocument=nil) or (FLocalDocument.History.Count(Undoing)=0) then Exit;
  Index:=0; Offset:=SourceCaret;
  FLocalDocument.Blocks[0]:=FSource;
  FLocalDocument.History.Restore(FLocalDocument,Undoing,1,Index,Offset);
  FEmptyScriptStart:=-1;
  FOptionalResumeOffset:=-1; FOptionalCommandStart:=-1; FOptionalTransient:=False; FOptionalBefore:='';
  FSource:=FLocalDocument.Blocks[0]; FLocalDocument.Blocks[0]:='';
  ParseSource; SetSourceCaret(Offset); NotifyChange;
end;
procedure TMathEditor.Undo;
begin StepLocalHistory(True); end;
procedure TMathEditor.Redo;
begin StepLocalHistory(False); end;
procedure TMathEditor.ClipboardCommand(Key:Word);
var A,B:Integer; Value,Body,Tail:string; N:TMathNode; Spans:TMathSpans;
begin
  if GeneratedTextActive then begin
    if Key=VK_A then begin FGeneratedAnchor:=0; FGeneratedFocus:=UTF8Length(FGeneratedPreview.RenderedText); Invalidate; end
    else if Key in [VK_C,VK_X] then begin
      if (FGeneratedAnchor>=0) and (FGeneratedAnchor<>FGeneratedFocus) then
        WriteClipboardText(FGeneratedPreview.SelectedText(FGeneratedAnchor,FGeneratedFocus))
      else WriteClipboardText(FGeneratedPreview.RenderedText);
    end;
    Exit;
  end;
  if CommandActive then
  begin
    case Key of
      VK_A:FCommandEdit.SelectAll;
      VK_C:FCommandEdit.CopyToClipboard;
      VK_X:FCommandEdit.CutToClipboard;
      VK_V:begin
        A:=FCommandEdit.SelStart; B:=FCommandEdit.SelLength; Value:=ReadClipboardText;
        if Value='' then Exit;
        FCommandEdit.Text:=UTF8Copy(FCommandEdit.Text,1,A)+Value+UTF8Copy(FCommandEdit.Text,A+B+1,MaxInt);
        FCommandEdit.SelStart:=A+UTF8Length(Value);
      end;
    end;
    Exit;
  end;
  if (Key in [VK_C,VK_X]) and SelectionRange(A,B) then
  begin
    if SelectingTableCells then WriteClipboardText(TableSelectionText)
    else WriteVisualClipboard(ProseFragment(FRoot,FSource,A,B),BodyClipboardFragment(FRoot,FSource,A,B,not FParagraph));
    if Key=VK_X then ReplaceSelection(''); Exit;
  end;
  case Key of
    VK_A:begin FSelectionAnchor:=0; SetSourceCaret(Length(FSource)); FSelectionAnchor:=0; Invalidate; end;
    VK_C,VK_X:if CurrentNode<>nil then
      begin
        N:=CurrentNode; A:=N.SourceStart; B:=A+MathSourceLength(N);
        WriteVisualClipboard(N.TeX,BodyClipboardFragment(FRoot,FSource,A,B,not FParagraph));
        if Key=VK_X then SetFieldText('');
      end;
    VK_V:begin
      if FParagraph and not InMath and not IsCodeField(CurrentNode) and not IsVerbatimField(CurrentNode) then Value:=ReadBodyClipboard
      else Value:=ReadClipboardText;
      if Value='' then Exit;
      if InMath and not InTextArgument and HasVisualClipboard then begin
        Spans:=FindMath(Value);
        if Length(Spans)=1 then begin
          Body:=Copy(Value,1,Spans[0].Start-1);
          Tail:=Copy(Value,Spans[0].Start+Spans[0].Count,MaxInt);
          if (((Body='$') or (Body='$$')) and (Tail=Body)) or
             ((Body='\(') and (Tail='\)')) or ((Body='\[') and (Tail='\]')) then
            Value:=Copy(Value,Spans[0].Start,Spans[0].Count);
        end;
      end;
      if Value<>'' then ReplaceSelection(Value);
    end;
  end;
end;

procedure TMathEditor.KeyDown(var Key:Word; Shift:TShiftState);
var C:TWinControl; Scroll:TScrollBox; X,Y:Integer; WasNormalizing:Boolean;
    {$IFDEF LCLgtk3}KeyText:string;{$ENDIF}
begin
  {$IFDEF LCLgtk3}
  if GTKPrintableKey(Shift,KeyText) then begin InputText(KeyText); Key:=0; Exit; end;
  {$ENDIF}
  FKeyboardSelecting:=(ssShift in Shift) and (Key in [VK_LEFT,VK_RIGHT,VK_UP,VK_DOWN,VK_HOME,VK_END]);
  Scroll:=nil;
  if FKeyboardSelecting then begin
    C:=Parent;
    while C<>nil do begin
      if C is TScrollBox then Scroll:=TScrollBox(C);
      C:=C.Parent;
    end;
    if Scroll<>nil then begin X:=Scroll.HorzScrollBar.Position; Y:=Scroll.VertScrollBar.Position; end;
  end;
  WasNormalizing:=FNormalizeOptional; FNormalizeOptional:=Key in [VK_BACK,VK_DELETE];
  try
    if FNormalizeOptional and (SourceCaret=FOptionalResumeOffset) then ActivateOptionalArgument;
    ProcessKeyDown(Key,Shift);
  finally
    FNormalizeOptional:=WasNormalizing;
    if Scroll<>nil then SetPreviewScroll(Scroll,X,Y);
    FKeyboardSelecting:=False;
  end;
end;
procedure TMathEditor.ProcessKeyDown(var Key:Word; Shift:TShiftState);
var S:string; N,Adjacent:TMathNode; A,B,Anchor:Integer; Selecting,Handled:Boolean;
begin
  if GeneratedKey(Key,Shift) then Exit;
  if Key=VK_CONTROL then UpdateLinkHover(True);
  if FReadOnly then begin inherited KeyDown(Key,Shift); Exit; end;
  if CommandActive then begin CommandKeyDown(FCommandEdit,Key,Shift); Exit; end;
  if MathShortcutKey(Key,Shift) then Exit;
  if not (Key in [VK_UP,VK_DOWN]) then FVerticalRun:=False;
  Handled:=False;
  if (Key=VK_RETURN) and (CurrentNode<>nil) and (CurrentNode.DefinitionArgument>=0) then begin
    NextField(1); Key:=0; Exit;
  end;
  if (Key=VK_RETURN) and IsDefinitionField(CurrentNode) then begin
    if not InMath or not EditGrid(IfThen(ssShift in Shift,0,1)) then InputText(LineEnding);
    Key:=0; Exit;
  end;
  if Assigned(FDocumentKey) then FDocumentKey(Self,Key,Shift,Handled);
  if Handled then begin Key:=0; Exit; end;
  if Key=VK_ESCAPE then begin Key:=0; if Assigned(FFinish) then FFinish(Self); Exit; end;
  if Key=VK_TAB then begin
    if EditingTable then MoveTable(0,IfThen(ssShift in Shift,-1,1),False)
    else if ssShift in Shift then NextField(-1) else NextField(1);
    Key:=0; Exit;
  end;
  if (ssCtrl in Shift) and not (Key in [VK_LEFT,VK_RIGHT]) then
  begin
    case Key of
      VK_Z:if ssShift in Shift then begin
        if Assigned(FRedoRequested) then FRedoRequested(Self) else Redo;
      end else if Assigned(FUndoRequested) then FUndoRequested(Self) else Undo;
      VK_Y:if Assigned(FRedoRequested) then FRedoRequested(Self) else Redo;
      VK_A,VK_C,VK_X,VK_V:ClipboardCommand(Key);
      VK_OEM_2:InsertStructure(mkFraction);
      VK_HOME,VK_END:begin
        Anchor:=FSelectionAnchor; if Anchor<0 then Anchor:=SourceCaret;
        if Key=VK_HOME then SetSourceCaret(0)
        else if FParagraph then SetSourceCaret(Length(TrimRight(FSource))) else SetSourceCaret(Length(FSource));
        if ssShift in Shift then SetSourceSelection(Anchor,SourceCaret);
      end;
      else begin inherited KeyDown(Key,Shift); Exit; end;
    end;
    Key:=0; Exit;
  end;
  N:=CurrentNode; if N=nil then Exit;
  Selecting:=(ssShift in Shift) and (Key in [VK_LEFT,VK_RIGHT,VK_UP,VK_DOWN,VK_HOME,VK_END]);
  Anchor:=FSelectionAnchor; if Anchor<0 then Anchor:=SourceCaret;
  if (Key in [VK_BACK,VK_DELETE]) and SelectionRange(A,B) then
  begin ReplaceSelection(''); Key:=0; Exit; end;
  if (Key in [VK_BACK,VK_DELETE]) and not FSelected and DeleteVerbatim(Key) then begin Key:=0; Exit; end;
  if (Key=VK_RETURN) and IsVerbatimField(N) then begin
    Adjacent:=N; while (Adjacent<>nil) and (Adjacent.Kind<>mkVerbatim) do Adjacent:=Adjacent.Parent;
    if Adjacent<>nil then begin
      if not SelectionRange(A,B) then begin A:=SourceCaret; B:=A; end;
      Commit(ReplaceSourceRange(FSource,A,B,LineEnding),A+Length(LineEnding));
    end;
    Key:=0; Exit;
  end;
  if (Key=VK_RETURN) and IsCodeField(N) then begin InputText(LineEnding); Key:=0; Exit; end;
  if (Key=VK_RETURN) and IsLabelField(N) then begin NextField(1); Key:=0; Exit; end;
  if EditingTable and not ((Key in [VK_UP,VK_DOWN]) and
    (FractionNeighbor(IfThen(Key=VK_UP,-1,1))<>nil)) then begin
    if ((Key=VK_UP) and MoveTable(-1,0,False)) or
       ((Key=VK_DOWN) and MoveTable(1,0,False)) or
       ((Key=VK_LEFT) and not Selecting and MoveTable(0,-1,True)) or
       ((Key=VK_RIGHT) and not Selecting and MoveTable(0,1,True)) then begin
      if Selecting then begin SetSourceSelection(Anchor,SourceCaret); if Assigned(FDocumentGesture) then FDocumentGesture(Self,Point(0,0),3,Shift); end;
      Key:=0; Exit;
    end;
    if Key=VK_TAB then begin MoveTable(0,IfThen(ssShift in Shift,-1,1),False); Key:=0; Exit; end;
    if Key=VK_RETURN then begin EditTable(1); Key:=0; Exit; end;
  end;
  if Key in [VK_LEFT,VK_RIGHT,VK_UP,VK_DOWN,VK_HOME,VK_END,VK_BACK,VK_DELETE,VK_RETURN] then
  begin
    if not Selecting then FSelectionAnchor:=-1;
    FSelectionFocus:=-1;
  end;
  if (Key in [VK_RETURN,VK_BACK,VK_DELETE]) and not InMath and EditList(Key) then begin Key:=0; Exit; end;
  if (Key=VK_BACK) and not FSelected and DeleteEmptyFormula then begin Key:=0; Exit; end;
  if (Key=VK_BACK) and not FSelected and SelectPreviousCommand then begin Key:=0; Exit; end;
  if (Key=VK_BACK) and not FSelected and DeleteStructure then begin Key:=0; Exit; end;
  if (Key=VK_BACK) and not FSelected and DeletePreviousMacro then begin Key:=0; Exit; end;
  if FParagraph and not InMath and Assigned(FBoundary) and not FSelected then
  begin
    if (Key in [VK_LEFT,VK_BACK]) and (Trim(Copy(FSource,1,SourceCaret))='') then
    begin FBoundary(Self,-1,Key=VK_BACK); Key:=0; Exit; end;
    if (Key in [VK_RIGHT,VK_DELETE]) and (Trim(Copy(FSource,SourceCaret+1,MaxInt))='') then
    begin FBoundary(Self,1,Key=VK_DELETE); Key:=0; Exit; end;
  end;
  case Key of
    VK_RETURN:begin
      if InMath and EditGrid(IfThen(ssShift in Shift,0,1)) then begin Key:=0; Exit; end;
      if BreakEnvironmentLine(ssShift in Shift) then begin Key:=0; Exit; end;
      if FParagraph and not InMath and Assigned(FParagraphBreak) then FParagraphBreak(Self)
      else NextField(1);
    end;
    VK_UP,VK_DOWN:begin
      if not MoveVertical(IfThen(Key=VK_UP,-1,1)) and Assigned(FBoundary) then
        FBoundary(Self,IfThen(Key=VK_UP,-1,1),False);
    end;
    VK_LEFT,VK_RIGHT:MoveHorizontal(IfThen(Key=VK_LEFT,-1,1),ssCtrl in Shift);
    VK_HOME:MoveLineEdge(False);
    VK_END:MoveLineEdge(True);
    VK_BACK,VK_DELETE:
      begin
        if FSelected then SetFieldText('')
        else begin
          if (N.Kind in [mkProse,mkText,mkTextCommand]) and (Key=VK_BACK) and (FCaret=0) and (FActive>0) then
          begin
            Adjacent:=TMathNode(FFields[FActive-1]);
            if (Adjacent.Kind in [mkProse,mkText,mkTextCommand]) and (MathSourceOffset(Adjacent)+Length(Adjacent.Text)=MathSourceOffset(N)) then
            begin Dec(FActive); N:=Adjacent; FCaret:=UTF8Length(N.Text); end;
          end;
          if (N.Kind in [mkProse,mkText,mkTextCommand]) and (Key=VK_DELETE) and (FCaret=UTF8Length(N.Text)) and (FActive<FFields.Count-1) then
          begin
            Adjacent:=TMathNode(FFields[FActive+1]);
            if (Adjacent.Kind in [mkProse,mkText,mkTextCommand]) and (MathSourceOffset(N)+Length(N.Text)=MathSourceOffset(Adjacent)) then
            begin Inc(FActive); N:=Adjacent; FCaret:=0; end;
          end;
          S:=N.Text;
          { Compute the deletion range without moving the pre-edit caret. }
          if not UnitTokenAt(FCaret+IfThen(Key=VK_BACK,-1,1),A,B) then begin
            if (N.Kind in [mkTextCommand,mkCommand]) and
               (((Key=VK_BACK) and (FCaret>0)) or ((Key=VK_DELETE) and (FCaret<UTF8Length(S)))) then begin
              A:=0; B:=UTF8Length(S);
            end else if not ((N.Kind=mkProse) and not IsVerbatimField(N) and not IsCodeField(N) and
               InterwordSpace(S,FCaret,A,B) and (((Key=VK_BACK) and (A<FCaret)) or
               ((Key=VK_DELETE) and (B>FCaret)))) then begin
              A:=FCaret-Ord(Key=VK_BACK); B:=A+1;
            end;
          end;
          if (A>=0) and (A<B) and (B<=UTF8Length(S)) then begin
            UTF8Delete(S,A+1,B-A); ApplyField(S,A);
          end;
        end;
      end;
    else begin inherited KeyDown(Key,Shift); Exit; end;
  end;
  if Selecting then
  begin
    FSelectionAnchor:=Anchor; FSelectionFocus:=-1;
    if Assigned(FDocumentGesture) then FDocumentGesture(Self,Point(0,0),3,Shift);
  end;
  Key:=0; Invalidate;
end;
procedure TMathEditor.UTF8KeyPress(var UTF8Key:TUTF8Char);
begin
  { Control shortcuts can also arrive as character events. Enter and Tab
    have already been handled by KeyDown. }
  if (UTF8Key<>'') and not (UTF8Key[1] in [#0..#31,#127]) then InputText(UTF8Key);
  UTF8Key:='';
end;
procedure TMathEditor.InputText(const AText:string);
var Value,Command:string; Handled,WasNormalizing,UnitField:Boolean; A,B,I,P:Integer; N:TMathNode; Key:Word;
    Preserve:TSysCharSet;
  procedure CommitField;
  begin
    if not SelectionRange(A,B) then begin A:=SourceCaret; B:=A; end;
    Commit(ReplaceSourceRange(FSource,A,B,Value),A+Length(Value));
  end;
begin
  if MathShortcutText(AText) then Exit;
  WasNormalizing:=FNormalizeOptional; FNormalizeOptional:=True;
  try
  if GeneratedTextActive then Exit;
  if FReadOnly then Exit;
  if not CommandActive and not SelectionRange(A,B) then ActivateOptionalArgument;
  N:=CurrentNode;
  P:=1; Command:=''; if N<>nil then Command:=ReadTeXCommand(N.Text,P);
  if (N<>nil) and IsGeneratedTeXCommand(Command) and not IsCodeField(N) then begin
    if FSelected or SelectionRange(A,B) then Exit;
  end;
  FVerticalRun:=False; Value:=AText; Handled:=False;
  if not CommandActive and Assigned(FDocumentText) and not IsDefinitionField(N) then FDocumentText(Self,Value,Handled);
  if Handled then Exit;
  if CommandActive then
  begin
    if (Value=' ') or (Value=#10) or (Value=#13) then begin
      Key:=VK_RETURN; if Value=' ' then Key:=VK_SPACE;
      CommandKeyDown(FCommandEdit,Key,[]);
    end
    else begin
      { GTK3 does not implement the native SelText replacement used by LCL.
        Replace the UTF-8 range explicitly and retain the command caret. }
      B:=FCommandEdit.SelLength; A:=FCommandEdit.SelStart;
      { GTK3 reports SelStart=0 when nothing is selected. }
      if B=0 then A:=FCommandEdit.CaretPos.X;
      A:=EnsureRange(A,0,UTF8Length(FCommandEdit.Text));
      FCommandFinishing:=True;
      try
        FCommandEdit.Text:=UTF8Copy(FCommandEdit.Text,1,A)+Value+UTF8Copy(FCommandEdit.Text,A+B+1,MaxInt);
        FCommandEdit.SelStart:=A+UTF8Length(Value); FCommandEdit.SelLength:=0;
      finally FCommandFinishing:=False; end;
      CommandChanged(FCommandEdit);
    end;
    Exit;
  end;
  if (N<>nil) and (N.DefinitionArgument>=0) then begin
    if not SelectionRange(A,B) then begin A:=SourceCaret; B:=A; end;
    I:=MathSourceOffset(N);
    if (A>=I) and (B<=I+Length(N.Text)) then begin
      Value:=Copy(N.Text,1,A-I)+Value+Copy(N.Text,B-I+1,MaxInt);
      ApplyField(Value,FieldCharOffset(N.Text,A-I)+UTF8Length(AText)); Exit;
    end;
  end;
  UnitField:=NativeUnitField;
  if IsCodeField(N) or (UnitField and (Value<>'\') and not ((Value=' ') and InMath)) then begin
    if UnitField then Value:=StringReplace(Value,'%','\%',[rfReplaceAll]);
    CommitField; Exit;
  end;
  if IsLabelField(N) then begin
    if Value=' ' then begin if not MathSpace then NextField(1); Exit; end;
    if (Value<>'') and (Ord(Value[1])>=33) and (Value<>'{') and (Value<>'}') and (Value<>'\') then CommitField;
    Exit;
  end;
  if IsVerbatimField(N) then begin
    if not SelectionRange(A,B) and (FCaret=UTF8Length(N.Text)) and
       (N.Parent<>nil) and (Value=N.Parent.Suffix) then begin
      SetSourceCaret(SourceCaret+Length(Value)); Exit;
    end;
    if (Value<>'') and (Ord(Value[1])>=32) then CommitField;
    Exit;
  end;
  if (Value=' ') and not SelectionRange(A,B) and MathSpace then Exit;
  if Value='\' then begin BeginCommand; Exit; end;
  if (Value='{') and ((InMath and not InTextArgument) or
     SelectionRange(A,B)) then
  begin ReplaceSelection('{'); Exit; end;
  if InMath and not InTextArgument and (Value='}') and (Copy(FSource,SourceCaret+1,1)='}') then
  begin SetSourceCaret(SourceCaret+1); Exit; end;
  if (FParagraph and not InMath) or InTextArgument then begin
    Preserve:=['~','\',#9,#10,#13];
    if (Pos('#',Value)>0) and IsDefinitionField(N) then Include(Preserve,'#');
    Value:=EscapeTeXText(Value,Preserve);
  end else Value:=StringReplace(Value,'%','\%',[rfReplaceAll]);
  if (Value<>'') and (Ord(Value[1])>=32) then ReplaceSelection(Value);
  finally FNormalizeOptional:=WasNormalizing; end;
end;
procedure TMathEditor.FieldNames(Dest:TStrings);
var I:Integer; N,P:TMathNode; S:string;
begin
  Dest.Clear;
  for I:=0 to FFields.Count-1 do
  begin
    N:=TMathNode(FFields[I]); S:=N.TeX; P:=N.Parent;
    while P<>nil do
    begin if P.Kind=mkCommand then begin S:=P.Text+' argument: '+S; Break; end; P:=P.Parent; end;
    Dest.Add(IntToStr(I+1)+': '+S);
  end;
end;
function TMathEditor.RegistryAtCaret:TMacroRegistry;
var Before:string;
begin
  LoadRegistry; Result:=FRegistry;
  if not FParagraph then Exit;
  Before:=Copy(FSource,1,SourceCaret);
  if not ContainsTeXDefinitions(Before,FRegistry) then Exit;
  Result:=FRegistry.Clone;
  try Result.ApplyDefinitions(Before); except Result.Free; raise; end;
end;
procedure TMathEditor.MacroNames(Dest:TStrings; ProjectOnly:Boolean);
var Scope:TMacroRegistry;
begin
  if not ProjectOnly then begin LoadRegistry; FRegistry.Names(Dest); Exit; end;
  Scope:=RegistryAtCaret;
  try Scope.Names(Dest,True); finally if Scope<>FRegistry then Scope.Free; end;
end;
function TMathEditor.MacroTemplate(const MacroName:string; RequiredSlot:PInteger):string;
var M:TMacroInfo; I,N:Integer; S:string; Scope:TMacroRegistry;
begin
  if RequiredSlot<>nil then RequiredSlot^:=0;
  S:=MacroName; if (S<>'') and (S[1]='\') then Delete(S,1,1);
  Scope:=RegistryAtCaret;
  try
    M:=Scope.Find(S); Result:='\'+S; N:=SuggestedArgumentCount(S);
    if (M=nil) or (M.PackageSource<>'') then begin
      if (N>=0) and (M<>nil) and (M.ArgCount<>N) then M:=nil;
      if S='genfrac' then begin
        if RequiredSlot<>nil then RequiredSlot^:=Length(Result)+9;
        Exit(Result+'{}{}{}{}{}{}');
      end;
      if S='cfrac' then Exit(Result+'{}{}');
    end;
    if Scope.Presentation and (BeamerArgumentCount(S)>=0) then begin
      for I:=1 to BeamerArgumentCount(S) do Result:=Result+'{}'; Exit;
    end;
    if IsExtensibleMathArrow(S) and ((M=nil) or (M.PackageSource<>'')) then Exit('\'+S+'[]{}');
    if M<>nil then begin
      S:=M.ArgumentTemplate(True,I);
      if (RequiredSlot<>nil) and (S<>'') then begin
        if I<0 then RequiredSlot^:=-1 else RequiredSlot^:=Length(Result)+I;
      end;
      Exit(Result+S);
    end;
  finally if Scope<>FRegistry then Scope.Free; end;
  if N<0 then Exit;
  for I:=1 to N do Result:=Result+'{}';
end;
finalization
  PreviewMeasureBitmap.Free;
end.
