unit MainForm;
{ SPDX-License-Identifier: GPL-3.0-or-later }

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  Classes, SysUtils, LResources, Contnrs, IniFiles, RibbonIcons, PlatformLibraries, DocumentOutline, DocumentSearch, Spin, ToolDialogs, ObjectDialogs, DiagramForm, FullSourceForm, PreambleForm, PreambleModel, BibliographyForm, MathCommands, TeXProject, SourceBuffers, LinkedSource, EditablePreamble, TeXTextStyle, TextSelectionStyle, TeXStyles, SourceRanges, SourceFonts, SourceStyle, SourceCompletion, TeXDocumentMetrics, TeXBibliography, TeXTables, TeXEditing, ParagraphModel, ProseEditing, UITheme, SettingsForm, AboutForm, SynEditTextBuffer, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls, Menus, Buttons, Types, LCLType, LCLIntf, LCLProc, LazUTF8, Math, MathModel, MathSelection, MathEditor, TeXMacros, CommandDefinition, DefinitionForm, TeXFontData, TeXGlyphs, TeXContext, PreviewImage, GeneratedPreview, VectorPreview, DiagramPreview, QuickAccessForm, DocumentInfo, SynEdit, SourceLinkMarkup, SynEditWrappedView, SynEditKeyCmds, SynEditTypes, SynHighlighterTeX, TeXDocument, TeXRenderer, EditorStatus, PagedView, SourcePDFView;

type
  TPluginToggle=class(TCheckBox)
  public
    StatePackage:string;
  end;
  TPluginActionButton=class(TActionGlyphButton)
  public
    RequiredPackage:string;
    ToolAvailable:Boolean;
  end;
  TStatusViewButton=class(TSpeedButton)
  protected
    procedure PaintBackground(var PaintRect:TRect); override;
  end;
  TStatusLabel=class(TLabel)
  protected
    procedure DoDrawText(var Bounds:TRect; Flags:Longint); override;
  end;
  TSourceParagraph=class(TSourceFields)
    Styles:TTeXStyles;
    Base:TTeXTextStyle;
    constructor Create(const Text,Header,Directory:string; Registry:TMacroRegistry);
    destructor Destroy; override;
  end;
  TParagraphCard = record
    Panel:TPreviewPanel;
    Image: TPreviewImage;
    Draft:TMathEditor;
    Preview:TPreviewContent;
    SourceKey,LayoutXML,Positions:string;
    LayoutPage,PreviewState,DocumentTop,DocumentBottom,MeasuredHeight:Integer;
    DocumentLeft,PanelWidth,ImageLeft,ImageWidth:Integer;
    SelectionModel:TParagraphSelection;
    Folded,PartlyFolded,Estimated:Boolean;
    procedure ApplyBounds;
    procedure Detach;
  end;
  TParagraphCards=array of TParagraphCard;
  TPreviewAnchor=record
    Block,Horizontal,Position,CaretY:Integer;
    Offset:Double;
    UseCaret:Boolean;
  end;
  PPreviewAnchor=^TPreviewAnchor;
  TOpenDocument=class
    Document:TTeXDocument;
    Linked:TLinkedSource;
    ReloadLinked:Boolean;
    PreviewContext:TTeXContext;
    Cards:TParagraphCards;
    Wrapped,Plain,Editor:TSynEdit;
    WrapPlugin:TLazSynEditLineWrapPlugin;
    Parking:TPanel;
    FileName,RootName,CacheContext,LastLog:string;
    Modified,Visual,NeedsPreview,PreambleExpanded,PluginSource,PageMode:Boolean;
    PluginText,FormatID,FormatName,SourceExtension:string;
    ObservedHeader,ObservedEnding,DiskKey:string;
    ObservedRevision:QWord;
    ActiveBlock,Anchor,Focus,ScrollX,ScrollY,EngineIndex,SourceHeight:Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  TMainForm = class(TForm)
  published
    QuickAccessBar: TPanel;
    QuickUndoButton: TSpeedButton;
    QuickRedoButton: TSpeedButton;
    QuickSaveButton: TSpeedButton;
    Ribbon: TPageControl;
    HomeTab: TTabSheet;
    InsertTab: TTabSheet;
    EquationTab: TTabSheet;
    ViewTab: TTabSheet;
    HomeEditingGroup: TGroupBox;
    HomeEditingCutButton,HomeEditingCopyButton,HomeEditingPasteButton,HomeEditingSelectallButton:TSpeedButton;
    HomeTextGroup: TGroupBox;
    HomeTextBoldButton: TSpeedButton;
    HomeTextItalicButton: TSpeedButton;
    HomeModeGroup: TGroupBox;
    HomeModeSourceButton: TSpeedButton;
    HomeModeEquationButton: TSpeedButton;
    HomeModePreviewButton: TSpeedButton;
    EngineGroup: TGroupBox;
    Engine: TComboBox;
    Scroll: TScrollBox;
    Status: TPanel;
    FileTabs:TTabControl;
    ZoomControls:TPanel;
    StatusZoom:TTrackBar;
    StatusZoomLabel:TLabel;
    Editor: TSynEdit;
    FormulaBox: TScrollBox;
    AppMenu: TMainMenu;
    FileMenu: TMenuItem;
    NewMenuItem: TMenuItem;
    OpenMenuItem: TMenuItem;
    SaveMenuItem: TMenuItem;
    SaveAsMenuItem: TMenuItem;
    FileSeparator: TMenuItem;
    ExitMenuItem: TMenuItem;
    EditMenu: TMenuItem;
    UndoMenuItem: TMenuItem;
    RedoMenuItem: TMenuItem;
    EditSeparator: TMenuItem;
    CutMenuItem: TMenuItem;
    CopyMenuItem: TMenuItem;
    PasteMenuItem: TMenuItem;
    SelectAllMenuItem: TMenuItem;
    FormatMenu: TMenuItem;
    BoldMenuItem: TMenuItem;
    ItalicMenuItem: TMenuItem;
    HeadingMenuItem: TMenuItem;
    NormalTextMenuItem:TMenuItem;
    SectionMenuItem,SubsectionMenuItem,SubsubsectionMenuItem:TMenuItem;
    SectionStarMenuItem,SubsectionStarMenuItem,SubsubsectionStarMenuItem:TMenuItem;
    SourceWrapMenuItem:TMenuItem;
    SourceWrapButton:TSpeedButton;
    InsertMenu: TMenuItem;
    ParagraphMenuItem: TMenuItem;
    EquationMenuItem: TMenuItem;
    InsertSeparator: TMenuItem;
    StructuresMenu: TMenuItem;
    FractionMenuItem: TMenuItem;
    RootMenuItem: TMenuItem;
    SuperscriptMenuItem: TMenuItem;
    SubscriptMenuItem: TMenuItem;
    TemplatesMenu: TMenuItem;
    TemplatesPlaceholder: TMenuItem;
    SymbolsMenu: TMenuItem;
    Symbol0MenuItem: TMenuItem;
    Symbol1MenuItem: TMenuItem;
    Symbol2MenuItem: TMenuItem;
    Symbol3MenuItem: TMenuItem;
    Symbol4MenuItem: TMenuItem;
    Symbol5MenuItem: TMenuItem;
    MacrosMenu: TMenuItem;
    MacrosPlaceholder: TMenuItem;
    NavigateMenu: TMenuItem;
    FormulaMenu: TMenuItem;
    FormulaPlaceholder: TMenuItem;
    FieldMenu: TMenuItem;
    FieldPlaceholder: TMenuItem;
    ViewMenu: TMenuItem;
    VisualMenuItem: TMenuItem;
    SourceMenuItem: TMenuItem;
    PreviewMenuItem: TMenuItem;
    ViewSeparator: TMenuItem;
    SettingsMenuItem: TMenuItem;
    LogMenuItem: TMenuItem;
    EngineMenu: TMenuItem;
    EnginePlaceholder: TMenuItem;
    Highlighter: TSynTeXSyn;
    Timer: TTimer;

    procedure ClipboardClick(Sender: TObject);
    procedure ContextPopup(Sender:TObject);
    procedure ContextEditClick(Sender:TObject);
    procedure OpenBibliography(Sender:TObject);
    procedure ExitClick(Sender: TObject);
    procedure PopulateSelectorMenu(Sender: TObject);
    procedure SelectorMenuClick(Sender: TObject);
    procedure AddClick(Sender: TObject);
    procedure Closing(Sender: TObject; var CanClose: Boolean);
    procedure EditorChanged(Sender: TObject);
    procedure EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EngineChanged(Sender: TObject);
    procedure EquationModeClick(Sender: TObject);
    procedure FormatClick(Sender: TObject);
    procedure SourceWrapClick(Sender:TObject);
    procedure InsertEquationClick(Sender: TObject);
    procedure LayoutCards(Sender: TObject);
    function CapturePreviewAnchor:TPreviewAnchor;
    procedure RestorePreviewAnchor(const Anchor:TPreviewAnchor);
    procedure LogClick(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure PreambleClick(Sender: TObject);
    procedure FormattingAction(Sender:TObject);
    procedure PreviewClick(Sender: TObject);
    procedure RedoClick(Sender: TObject);
    procedure SaveAsClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure SourceModeClick(Sender: TObject);
    procedure StructureClick(Sender: TObject);
    procedure SymbolClick(Sender: TObject);
    procedure Tick(Sender: TObject);
    procedure UndoClick(Sender: TObject);
    procedure WindowActivated(Sender: TObject);
    procedure WindowDeactivated(Sender: TObject);
    procedure StatusZoomChanged(Sender:TObject);
  private
    FFocusMode,FFocusNavigation,FFocusRibbon,FFocusQuick,FFocusTabs:Boolean;
    FFocusState:TWindowState;
    FFocusBounds:TRect;
    FFocusExit:TSpeedButton;
    procedure InitExtendedWorkspace;
    procedure FocusModeClick(Sender:TObject);
    procedure PagedViewClick(Sender:TObject);
    function RestoreContinuousWorkspace:Integer;
    procedure ContinuousViewClick(Sender:TObject);
    procedure PagedSourceChanged(Sender:TObject);
    procedure PagedSelectionChanged(Sender:TObject);
  private
    FPagedView:TPagedEditor;
    FPluginSourcePane:TPanel;
    FPluginSourceSplit:TSplitter;
    FPluginSourceDue:QWord;
    FFormatMenu:TMenuItem;
    procedure RefreshDocumentFormatMenus;
    procedure FormatPluginSelection(const Command:string);
    function PluginSourceActive:Boolean;
    procedure ShowPluginSourceEditor;
    procedure RefreshPluginSource;
    procedure ExportPluginTeX(Sender:TObject);
  private
    FAddonsTab:TTabSheet;
    FAddonsRow:TScrollBox;
    FToolPanel,FStatusActions:TPanel;
    FToolProgress:TProgressBar;
    FToolMessage:string;
    FToolMessageUntil:QWord;
    FCloseAfterTool:Boolean;
    procedure ToolStatus(const Title:string; Running:Boolean);
    procedure CancelToolClick(Sender:TObject);
    procedure CloseAfterTool(Data:PtrInt);
    procedure RefreshAddonsRibbon;
    procedure RefreshAddonChecks;
    procedure AddonActionClick(Sender:TObject);
    procedure AddonsClick(Sender:TObject);
    procedure ShortcutsClick(Sender:TObject);
    procedure ImportDataClick(Sender:TObject);
    procedure ImportDocumentClick(Sender:TObject);
    procedure CheckWriteTarget(const Path:string; ExceptTab:Integer=-1);
    procedure OpenPluginDocumentClick(Sender:TObject);
    procedure NewPluginDocumentClick(Sender:TObject);
    procedure OpenPluginSource(const Path:string; const FormatID:string='');
    procedure ExportProjectClick(Sender:TObject);
    procedure FootnoteClick(Sender:TObject);
    procedure InsertBodySource(const Value:string);
    function EditingMath:Boolean;
  private
    FSessions:TObjectList;
    FSessionIndex:Integer;
    FSwitchingDocument:Boolean;
    FPreviewLayoutDeadline,FMeasurePagesAfter:QWord;
    FOutlines:TOutlineBatch;
    FLastPreviewScroll:TPoint;
    FDragTab:Integer;
    FDragTabOrigin:TPoint;
    FClosingTab:TOpenDocument;
    FPressedCloseTab:Integer;
    FTextTabClose:Boolean;
    FLinkedPath,FLinkedRoot:string;
    TabMoveLeft,TabMoveRight:TMenuItem;
    FEffectivePreamble,FProjectBefore,FProjectAfter,FProjectHeader,FContextPreamble:string;
    FSourceFontPreference:string;
    FDiagramRevision:QWord;
    FormulaSourceButton:TSpeedButton;
    FPermanentAvailable,FRealtimeCompile,FManualPreview,FCompilerAvailable:Boolean;
    FPreambleFields:TEditablePreamble;
    FPreambleRefreshDue,FMemoryTrimDue,FDocumentRefreshDue:QWord;
    FPreamblePanel,FBodySeparator,FPreambleToggle:TPreviewPanel;
    FSourceParagraph:TSourceParagraph;
    FPreambleEditing,FPreviewOnly,FPreambleExpanded:Boolean;
    function PreambleContentVisible:Boolean;
    function PreambleAvailable:Boolean;
    procedure SetPreambleExpanded(Value:Boolean);
    procedure TogglePreamble(Sender:TObject);
    procedure UpdatePreambleVisibility(ScrollPosition:Integer);
    procedure RefreshPreambleEditor;
    procedure PreambleChanged(Sender:TObject);
    procedure PreambleSelected(Sender:TObject);
    procedure PreambleBoundary(Sender:TObject; Direction:Integer; Merge:Boolean);
    procedure RefreshFontControls;
    procedure UpdateFontControls(const Selection:TTeXTextSelection);
    procedure UpdateParagraphControl(const Style:string);
    function CurrentVisualEditor:TMathEditor;
    procedure InitDocumentTabs;
    procedure StoreDocumentTab;
    procedure FileTabChanged(Sender:TObject);
    procedure FileTabCloseClicked(Sender:TObject);
    procedure CloseFileTabAsync(Data:PtrInt);
    procedure CloseFileTab(Sender:TObject);
    function FileTabCloseHit(X,Y:Integer):Integer;
    procedure FileTabMouseDown(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
    procedure FileTabMouseMove(Sender:TObject; Shift:TShiftState; X,Y:Integer);
    procedure FileTabMouseUp(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
    procedure FileTabPopup(Sender:TObject);
    procedure MoveFileTabClick(Sender:TObject);
    function QueueLinkedFile(const Source:string; Offset:Integer):Boolean;
    procedure OpenLinkedFileAsync(Data:PtrInt);
    procedure SourceMouseDown(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
    procedure VisualLinkClick(Sender:TObject; Offset:Integer; var Handled:Boolean);
    procedure PreviewDoubleClick(Sender:TObject);
    procedure CloseFileClick(Sender:TObject);
    procedure SaveAllClick(Sender:TObject);
    procedure OpenLinkedFiles(Sender:TObject);
    procedure OpenRootClick(Sender:TObject);
    function Project(Refreshing:TLinkedSource=nil):TTeXProject;
    function DocumentDirectory:string;
    procedure NotifyProjectChanged;
    procedure GuideClick(Sender:TObject);
    procedure RefreshProjectContext;
    function ProjectDelta:Integer;
    procedure LoadPagedDocument;
    procedure InvalidateProjectContext;
    function ParagraphPreviewJob:TRenderThread;
    procedure UpdateSourceFonts;
    function SyncDocumentPackages:string;
    procedure UpdatePreviewCards(State:Integer);
    function LinkedProject:TLinkedSource;
    function FileDocumentSource(Session:TOpenDocument):string;
    function SyncLinkedSource:Boolean;
    procedure LinkedSourceReady(Data:PtrInt);
    procedure ToggleInlineSubfiles(Sender:TObject);
    procedure SaveLinkedProject(const Path:string);
  private
    FSyncingLinked,FLinkedRefreshQueued,FRestoreInlineSubfiles:Boolean;
    FInlineSubfilesCheck:TCheckBox;
    FInlineSubfilesMenu:TMenuItem;
    FFamilyChoice,FSizeChoice,FParagraphChoice,FClosingChoice:TComboBox;
    FParagraphMenu:TMenuItem;
    FParagraphStyles:string;
    FStyleCommitTick:QWord;
    FPlainCommandsCurrent:Boolean;
    FLinkedBoundaries:TSourceBoundaries;
    FFoldedSources:TSourceRanges;
    FSubfileTogglePath,FSubfileToggleRoot:string;
    FLinkedBoundaryPanels:array of TPreviewPanel;
    procedure ToggleSubfileReady(Data:PtrInt);
    procedure UpdateLinkedBoundaries;
    procedure PlaceLinkedBoundaries(Block:Integer; Ending:Boolean; var Y:Integer; X,AWidth:Integer);
    procedure SubfileBoundaryClick(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
  private
    FNavigation:TPanel;
    FSearch:TDocumentSearch;
    FNavigationTree:TTreeView;
    FNavigationMenu:TMenuItem;
    FViewRibbon:TTabSheet;
    FNavigationCheck:TCheckBox;
    FOutline:TOutlineEntries;
    FNavigationRevision:Integer;
    FPDFWorker:TRenderThread;
    FPDFDestination,FPDFPath,FGeneratedCommand:string;
    FGeneratedTarget:Integer;
    FGeneratedConfigure:Boolean;
    procedure GeneratedAction(Sender:TObject; const Command:string; Target:Integer; Configure:Boolean);
    procedure GeneratedActionReady(Data:PtrInt);
    procedure InitWorkspace;
    procedure ToggleNavigation(Sender:TObject);
    procedure RefreshNavigation;
    procedure NavigateToSource(Offset:Integer);
    procedure NavigateOutline(Sender:TObject; Node:TTreeNode);
    procedure OpenSubfileClick(Sender:TObject);
    {$IFDEF LCLgtk3}
    procedure GTKEditorArrow(Sender:TObject; var Key:Word; Shift:TShiftState);
    {$ENDIF}
    procedure WorkspaceKeyDown(Sender:TObject; var Key:Word; Shift:TShiftState);
    procedure ToggleMathSelection(Sender:TObject);
    procedure SelectionSourceClick(Sender:TObject);
    procedure DefineCommandClick(Sender:TObject);
    procedure RenewCommandClick(Sender:TObject);
    procedure DeclareOperatorClick(Sender:TObject);
    procedure InsertCommandDefinition(const Kind:string);
    function NativeDocumentSource:string;
    procedure StartPDF(const Destination:string);
    procedure ExportPDF(Sender:TObject);
    procedure PreviewPDF(Sender:TObject);
    procedure CompletePDF;
  private
    FBibliographyCommand:TMenuItem;
    HistoryPopup:TPopupMenu;
    AppearanceChoice,ZoomChoice:TComboBox;
    FUpdatingRibbon,FApplyingSettings,FSourceLayoutQueued:Boolean;
    FPreviewPercent,FSourceHeight,FSourceDragY,FSourceDragHeight:Integer;
    FLayoutZoom:Double;
    FScaleClamped:Boolean;
    FClampAnchor,FClampPosition,FClampBlock:Integer;
    FClampOffset:Double;
    FUpdatingZoom,FFitWidth,FFitPage:Boolean;
    FPreviewMarginRevision,FPreviewMarginLeft,FPreviewMarginRight:Integer;
    FQuickOrder,FQuickCatalog:TStringList;
    FCommandSearchButton:TSpeedButton;
    FRibbonFullHeight:Integer;
    FRibbonCollapsed:Boolean;
    FStatusModes:array[0..4] of TSpeedButton;
    FQuickOverflow:TSpeedButton;
    FQuickMenu:TPopupMenu;
    FStatusCache:TEditorStatusCache;
    FStatusPopup:TPopupMenu;
    FStatusDetails:TPanel;
    FStatusTextWidth:Integer;
    FStatusTrail,FStatusMetrics:TLabel;
    FStatusShow:array[0..3] of Boolean;
    FSourceCommandPath:string;
    procedure InitStatusBar;
    procedure UpdateStatusBar;
    procedure StatusOptionClick(Sender:TObject);
    procedure BuildQuickCatalog;
    function QuickControl(const Key:string):TControl;
    procedure QuickRibbonClick(Sender:TObject);
    procedure QuickOverflowClick(Sender:TObject);
    procedure SyncQuickAccess;
  private
    TablesTab,FiguresTab,TheoremsTab:TTabSheet;
    ColorBoxesTab,ListingsTab:TTabSheet;
    FigureImageButton,FigureDiagramButton,FigureCaptionButton:TSpeedButton;
    CommandsTab:TTabSheet;
    DefinitionKind:TComboBox;
    FUpdatingDefinition:Boolean;
    DefinitionSourceButton:TSpeedButton;
    procedure DefinitionAction(Sender:TObject);
    procedure RefreshDefinitionControls;
    procedure DefinitionKindChanged(Sender:TObject);
  private
    FFullSource:TFullSourceForm;
    FSplitView:TSourcePDFView;
    FSplitLocateFile:string;
    FSplitLocateLine,FSplitLocateColumn:Integer;
    FSyncingFullSource:Boolean;
    procedure SplitViewClick(Sender:TObject);
    procedure ExitSplitView;
    procedure SplitSourceLocation(Sender:TObject; const Path:string; Line,Column:Integer);
    procedure SplitLocateReady(Data:PtrInt);
    procedure SplitMessage(Sender:TObject; const AText:string);
    procedure UpdateContextTabs(InEquation,InTable,InTheorem:Boolean; ActivateTab:Boolean=True; InFigure:Boolean=False);
    procedure FullSourceClick(Sender:TObject);
    procedure FullSourceChanged(Sender:TObject; const Edited:string);
    procedure FullSourceSelection(Sender:TObject);
    procedure LocateSourceFromPreview(Sender:TObject);
    procedure LocatePreviewFromSource(Sender:TObject);
    procedure SyncFullSource(Force:Boolean=False);
    procedure ReadDocumentSelection(out Anchor,Focus:Integer; Ranges:PSourceRanges=nil);
    procedure SelectDocumentRange(Anchor,Focus:Integer; FromSource:Boolean);
    procedure ApplyDocumentSource(const Edited:string; var Anchor,Focus:Integer);
    procedure FindClick(Sender:TObject);
    procedure GoToClick(Sender:TObject);
    procedure RevealSearchResult;
    procedure ReadSearch(var Doc:TSearchDocument);
    procedure ApplySearch(const Doc:TSearchDocument; ChangedText:Boolean);
    procedure ReturnFromSearch(Sender:TObject);
    procedure StatusZoomClick(Sender:TObject);
  private
    SourceGrip:TPanel;
    QuickUndoList,QuickRedoList:TSpeedButton;
    procedure SelectZoom(Choice:TComboBox; Percent:Integer);
    procedure SetPreviewPercent(Percent:Integer; SaveSetting:Boolean=True);
    procedure SetFitWidth(SaveSetting:Boolean=True);
    procedure SetFitPage;
    function PreviewContentWidth:Integer;
    function PreviewGeometry(LayoutWidth,DocumentWidth:Integer; out CardWidth:Integer):Double;
    function PreviewScalePercent:Integer;
    procedure SourceLayoutReady(Data:PtrInt);
    procedure BuildRibbon;
    procedure BuildMenu;
    procedure FindCommandClick(Sender:TObject);
    procedure UpdateRibbonVisibility;
    procedure UpdateCommandAvailability(InEquation,InTable,InFigure,InTheorem:Boolean);
    procedure ToggleRibbon(Sender:TObject);
    procedure RibbonAction(Sender:TObject);
    procedure RibbonChoice(Sender:TObject);
    procedure RefreshParagraphStyles(Sender:TObject);
    procedure RibbonChoiceMenu(Sender:TObject);
    procedure StyleChoiceEntered(Sender:TObject);
    procedure RestoreRibbonEditFocus(Data:PtrInt);
    procedure TextColorMenu(Sender:TObject);
    procedure RibbonDropDown(Sender:TObject);
    procedure ConfigureQuickAccess(Sender:TObject);
    procedure LayoutQuickAccess(Sender:TObject=nil);
    function QuickActionControl(ID:Integer):TControl;
    procedure SourceGripDown(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
    procedure SourceGripMove(Sender:TObject; Shift:TShiftState; X,Y:Integer);
    procedure SourceGripUp(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
    procedure SetupTools;
    procedure SourceSelectionChanged(Sender:TObject; Changes:TSynStatusChanges);
    procedure CompletionContext(Source:TSynEdit; out Prefix,Directory,AEngine:string; out MathMode,AEnabled:Boolean);
    procedure RequirePackages(const Packages:string; const Declaration:string='');
    procedure ExecuteTool(Sender:TObject);
    procedure ToolCommandClick(Sender:TObject);
    function ObjectTool(const Code:string):Boolean;
    procedure OpenFigure(Sender:TObject);
    procedure HistoryClick(Sender:TObject);
    procedure HistoryItemClick(Sender:TObject);
    procedure PreferencesClick(Sender:TObject);
    procedure AboutClick(Sender:TObject);
    procedure EnvironmentCheckClick(Sender:TObject);
    procedure PropertiesClick(Sender:TObject);
    procedure DocumentInfoClick(Sender:TObject);
    procedure ApplySourceAppearance;
    procedure ApplyAppearance;
  private
    FSourceBeforeCommand:string;
    FSourceUndoBlock,FReblockQueued,FReblockHadBreak:Boolean;
    FReblockIndex:Integer;
    procedure SourceCommandBefore(Sender:TObject; var Command:TSynEditorCommand; var AChar:TUTF8Char; Data:Pointer);
    procedure SourceCommandAfter(Sender:TObject; var Command:TSynEditorCommand; var AChar:TUTF8Char; Data:Pointer);
    procedure QueueReblock;
    procedure ReblockParagraph(Data:PtrInt);
    procedure ParagraphBreak(Sender:TObject);
    procedure ParagraphBoundary(Sender:TObject; Direction:Integer; Merge:Boolean);
  private
    Document: TTeXDocument;
    FRestoringHistory:Boolean;
    SourceTools:TPanel;
    Cards:TParagraphCards;
    FViewportFirst,FViewportAfter,FViewportEditor:Integer;
    FContinuousEditor:TMathEditor;
    SourceWrap:TLazSynEditLineWrapPlugin;
    WrappedEditor,PlainEditor:TSynEdit;
    EditPopup:TPopupMenu;
    FSelectionStartBlock,FSelectionStartOffset,FSelectionEndBlock,FSelectionEndOffset:Integer;
    FMarkedFirst,FMarkedAfter:Integer;
    FDocumentDragging:Boolean;
    FSelectionRegistry:TMacroRegistry;
    FSelectionContext:TTeXContext;
    FSelectionRevision,FSelectionBlock:Integer;
    FSelectionHeader:string;
    procedure ResetSelectionMarks(First:Integer=0; Last:Integer=-1);
    procedure ClearDocumentSelection;
    function PreviewContext:TTeXContext;
    function SelectionContext(const Directory:string):TTeXContext;
    function SelectionCommands(Index:Integer):TMacroRegistry;
    function SelectionModelFor(Index:Integer):TParagraphSelection;
    procedure NormalizeParagraphSelection(Index:Integer; var A,B:Integer);
    function ParagraphHitOffset(Index:Integer; P:TPoint):Integer;
    procedure RevealVisualCaret;
    procedure RevealDocumentPoint(P:TPoint);
    procedure LayoutPreview(Keep:PPreviewAnchor; Measuring:Boolean=False);
    procedure PreviewCardRange(FirstY,LastY:Integer; out First,After:Integer);
    procedure EditorIdle(Sender:TObject; var Done:Boolean);
    procedure RefreshMeasuredPreviews(Diagrams:Boolean);
    function UpdatePreviewViewport:Boolean;
    procedure TrimPreviewCaches;
    procedure CompleteParagraphPreview;
    function DocumentSelectionBounds(out A,AO,B,BO:Integer):Boolean;
    procedure UpdateDocumentSelection;
    procedure DocumentGesture(Sender:TObject; ScreenPoint:TPoint; Phase:Integer; Shift:TShiftState);
    procedure DocumentKey(Sender:TObject; Key:Word; Shift:TShiftState; var Handled:Boolean);
    procedure DocumentText(Sender:TObject; const Value:string; var Handled:Boolean);
    procedure PreviewMouseDown(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
    function SelectedDocumentText(ForClipboard:Boolean=False):string;
    procedure ReplaceDocumentSelection(const Value:string);

  private
    EquationMode: Boolean;
    CacheContext: string;
    Worker: TRenderThread;
    FileName, LastLog: string;
    ActiveBlock, Revision: Integer;
    Modified, FLoading, Pending, FLayoutBusy, FTickBusy, FPreviewRasterFallback: Boolean;
    Due: QWord;
    procedure RecordVisualEdit(Caret:Integer=-1);
    function HistorySource:TSynEdit;
    procedure UpdateHistoryControls;
    procedure PrepareHistory(Sender:TObject);
    procedure NavigateHistory(Undoing:Boolean; Steps:Integer=1);
    function SearchEntry(const Title:string; Entries:TStrings; Current:Integer):Integer;
    function SelectorEntries(Kind:Integer; Entries:TStrings):Integer;
    procedure InsertEquationTemplate(Index:Integer);
    procedure FinishInput;
    procedure BuildCards;
    procedure VisualSelectionChanged(Sender:TObject);
    procedure FormulaChanged(Sender: TObject);
    procedure LoadEquation;
    procedure CardClick(Sender: TObject);
    procedure EditBlock(Index: Integer);
    procedure QueuePreview(LocalEdit:Boolean=False; CompileNow:Boolean=False);
    procedure CheckPreviewTools;
    function UseCompiledPreview:Boolean;
    procedure ClearCompiledPreviews;
    procedure UpdateParagraph(const Value:string);
    procedure UpdateTitle;
    function SaveDocument(ChooseName: Boolean): Boolean;
    function MayDiscard: Boolean;
    procedure ShowText(const Title, Value: string);
    function BodyEditor:TMathEditor;
    function BodyEditing:Boolean;
    property FormulaEditor:TMathEditor read BodyEditor write FContinuousEditor;
    {$IFDEF LCLgtk3}procedure SizeInitialWindow(Data:PtrInt);{$ENDIF}
  public
    PreambleEditor:TMathEditor;
    StatusText:string;
    function PreviewImageAt(Index:Integer):TPreviewImage;
    property PreambleExpanded:Boolean read FPreambleExpanded write SetPreambleExpanded;
    procedure LoadDocument(const Path:string; Reload:Boolean=False);
    procedure SwitchDocument(Index:Integer);
    procedure MoveDocument(FromIndex,ToIndex:Integer);
    function OpenFileCount:Integer;
    function ImportDocument(const SourcePath,Destination:string):string;
    function OpenFileName(Index:Integer):string;
    procedure ApplySettings(Sender:TObject);
    constructor Create(TheOwner: TComponent); override;
    destructor Destroy; override;
  end;

var MainWindow: TMainForm;

implementation
uses {$IFDEF LCLgtk3}Gtk3Widgets, LazGtk3, UnicodeEdits,{$ENDIF} AtomicFiles, FigureRasters, TeXColors, SourceSelectionMarkup, EditorClipboard, TeXFonts, EnvironmentForm, SymbolBrowser, CommandSearch, ToolJobs, ImportForms, AddonForm, TeXRules, MathSpacing, TeXFileSearch, TeXInputs,
  ShortcutsForm, DocumentFormats, ExtensionFormats, AddonModel, AddonContext, PluginRunner, FPJSON, Zipper, URIParser, FileUtil, BeamerModel, EnvironmentCheckForm;

type TSourceEditorAccess = class(TSynEdit);
  TQuickRibbonButton=class(TSpeedButton)
    Source:TControl;
  end;
  TCommandRibbonButton=class(TSpeedButton)
    MenuCommand:TMenuItem;
  end;

{$R *.lfm}

const EagerPreviewLimit=24;
      MenuEntryLimit=14;
      TextStylePrefix='@textstyle:';
      Starter = '\documentclass[12pt]{article}' + LineEnding +
  '\usepackage{amsmath,amssymb}' + LineEnding +
  '\usepackage[margin=1in]{geometry}' + LineEnding +
  '\begin{document}' + LineEnding +
  '\section*{Welcome to PasTeX}' + LineEnding +
  'Click text or a formula to edit it visually. Use Source to edit LaTeX manually.' +
  LineEnding + LineEnding +
  'Inline mathematics, such as $e^{i\pi}+1=0$, stays right beside your text.' +
  LineEnding + LineEnding +
  '\begin{align}' + LineEnding +
  '  \int_0^\infty e^{-x^2}\,dx &= \frac{\sqrt{\pi}}{2}, \\' + LineEnding +
  '  \sum_{n=1}^\infty \frac{1}{n^2} &= \frac{\pi^2}{6}.' + LineEnding +
  '\end{align}' + LineEnding + LineEnding +
  'Use Document settings to edit packages and custom commands. Blank lines separate paragraphs.' +
  LineEnding + '\end{document}' + LineEnding;

const QuickSymbols:array[0..5] of string=('\alpha','\beta','\pi','\sum','\int','\infty');
      EquationLayouts='equation equation* align align* alignat alignat* flalign flalign* gather gather* '+
        'multline multline* eqnarray eqnarray*';
      GridLabels:array[0..7] of string = ('Insert row above','Insert row below','Delete row','Insert column before',
        'Insert column after','Delete column','Duplicate row','Duplicate column');

procedure SetMenuChecked(Item:TMenuItem; Value:Boolean);
var Handler:TNotifyEvent;
begin
  { GTK3 chooses a checkable widget when a menu first appears. }
  {$IFDEF LCLgtk3}Item.ShowAlwaysCheckable:=True;{$ENDIF}
  if Item.Checked=Value then Exit;
  { GTK3 emits activate while setting a native check item. A state refresh
    must never execute its editing command. }
  Handler:=Item.OnClick; Item.OnClick:=nil;
  try Item.Checked:=Value; finally Item.OnClick:=Handler; end;
end;

function MenuTextStyle(Item:TObject):string;
begin
  Result:='';
  if (Item is TMenuItem) and (Copy(TMenuItem(Item).Hint,1,Length(TextStylePrefix))=TextStylePrefix) then
    Result:=Copy(TMenuItem(Item).Hint,Length(TextStylePrefix)+1,MaxInt);
end;
{$I mainformtools.inc}
{$I mainformribbon.inc}
{$I mainformmenus.inc}
{$I mainformsource.inc}
{$I mainformsearch.inc}
{$I mainformpreamble.inc}
{$I mainformobjects.inc}
type
  TParagraphKeys=class(TStringList)
  protected
    function DoCompareText(const A,B:string):PtrInt; override;
  end;
function CompareParagraphs(const A,B:string):PtrInt;
var L,R,ALen,BLen:Integer;
  procedure Bounds(const S:string; out First,Count:Integer);
  begin
    First:=1; Count:=Length(S);
    while (First<=Count) and (S[First]<=' ') do Inc(First);
    while (Count>=First) and (S[Count]<=' ') do Dec(Count);
    Dec(Count,First-1);
  end;
begin
  { Keep the document's string on each card. Ignore surrounding whitespace
    when matching previews after paragraph breaks move. }
  if Pointer(A)=Pointer(B) then Exit(0);
  Bounds(A,L,ALen); Bounds(B,R,BLen);
  Result:=ALen-BLen;
  if (Result=0) and (ALen>0) then Result:=CompareByte(A[L],B[R],ALen);
end;
function TParagraphKeys.DoCompareText(const A,B:string):PtrInt;
begin Result:=CompareParagraphs(A,B); end;

{$I mainformdocuments.inc}
{$I mainformlinked.inc}
{$I mainformworkspace.inc}
{$I mainformstatus.inc}
{$I mainformextended.inc}
{$I mainformformats.inc}
{$I mainformaddons.inc}

{$IFDEF LCLgtk3}
procedure TMainForm.SizeInitialWindow(Data:PtrInt);
var Area:TRect; W,H:Integer;
begin
  { GTK centres the temporary window before applying the form constraints. }
  if WindowState<>wsNormal then Exit;
  Area:=Screen.PrimaryMonitor.WorkareaRect;
  W:=Min(Scale96ToForm(1180),Area.Width-32);
  H:=Min(Scale96ToForm(860),Area.Height-80);
  SetBounds(Area.Left+(Area.Width-W) div 2,Area.Top+(Area.Height-H) div 2,W,H);
end;
{$ENDIF}

constructor TMainForm.Create(TheOwner: TComponent);
var I:Integer; Control:TControl; WrapIcon:TBitmap;
begin
  { Suppress editor/layout events while the form resource is being streamed. }
  FSelectionStartBlock:=-1; FSelectionEndBlock:=-1; FViewportAfter:=-1;
  ActiveBlock:=-1; FLoading:=True; FLayoutBusy:=True; FPreviewPercent:=100; FPreviewMarginRevision:=-1;
  inherited Create(TheOwner);
  {$IFDEF LCLgtk3}Position:=poDesigned;{$ENDIF}
  DeferLargeFigures(True);
  SourceCompletionContext:=@CompletionContext;
  Editor.SetDefaultKeystrokes; Editor.ResetMouseActions;
  Editor.ReadOnly:=False;
  SourceWrap:=TWrappedSource.Create(Editor);
  WrappedEditor:=Editor;
  { Closing the original tab must not clear the published Editor field while
    it points to another tab's widget. TComponent clears fields by name. }
  WrappedEditor.Name:='InitialSourceEditor'; Editor:=WrappedEditor;
  UseNativeSourceFonts(Editor); EnableSourceLinks(Editor);
  Editor.Options:=Editor.Options+[eoPersistentCaret]-[eoScrollPastEol];
  Editor.Options2:=Editor.Options2+[eoPersistentCaretStopBlink]-[eoScrollPastEolAddPage,eoScrollPastEolAutoCaret];
  Editor.ScrollBars:=ssVertical; Editor.LeftChar:=1;
  WrapIcon:=TBitmap.Create;
  try
    WrapIcon.SetSize(24,24);
    with WrapIcon.Canvas do
    begin
      Brush.Color:=clFuchsia; FillRect(Rect(0,0,24,24));
      Pen.Color:=$533617; Pen.Width:=2;
      MoveTo(3,5); LineTo(21,5);
      MoveTo(3,10); LineTo(16,10); LineTo(20,13); LineTo(20,17); LineTo(12,17);
      MoveTo(15,14); LineTo(12,17); LineTo(15,20);
      MoveTo(3,16); LineTo(8,16);
    end;
    WrapIcon.Transparent:=True; SourceWrapButton.Glyph.Assign(WrapIcon);
  finally WrapIcon.Free; end;
  Editor.OnProcessCommand:=@SourceCommandBefore;
  Editor.OnCommandProcessed:=@SourceCommandAfter; Editor.OnStatusChange:=@SourceSelectionChanged;
  Editor.OnMouseDown:=@SourceMouseDown;
  for I:=0 to ComponentCount-1 do
    if Components[I] is TSpeedButton then
    begin
      Control:=TControl(Components[I]);
      Control.AccessibleName:=Control.Hint;
    end;
  Document:=TTeXDocument.Create; FSelectionRegistry:=TMacroRegistry.Create;
  FSelectionContext:=TTeXContext.Create; FSelectionRevision:=-1;
  EquationMode:=True;
  { The custom canvas and document-dependent cards are runtime controls. }
  FormulaEditor:=TMathEditor.Create(Self); FormulaEditor.Parent:=FormulaBox;
  FormulaEditor.OnDocumentGesture:=@DocumentGesture;
  FormulaEditor.OnSourceLink:=@VisualLinkClick; FormulaEditor.OnGeneratedAction:=@GeneratedAction;
  FormulaEditor.OnDocumentKey:=@DocumentKey;
  FormulaEditor.OnDocumentText:=@DocumentText;
  EditPopup:=TPopupMenu.Create(Self); EditPopup.OnPopup:=@ContextPopup;
  FormulaEditor.PopupMenu:=EditPopup; Editor.PopupMenu:=EditPopup;
  FormulaEditor.OnChange:=@FormulaChanged; FormulaEditor.OnFinish:=@PreviewClick;
  FormulaEditor.OnFigureEdit:=@OpenFigure;
  FormulaEditor.OnLayout:=@LayoutCards; FormulaEditor.OnSelectionChange:=@VisualSelectionChanged;
  FormulaEditor.OnUndo:=@UndoClick; FormulaEditor.OnRedo:=@RedoClick;
  FormulaEditor.OnParagraphBreak:=@ParagraphBreak; FormulaEditor.OnBoundary:=@ParagraphBoundary;
  FLoading:=False; FLayoutBusy:=False;
  Document.Parse(Starter); BuildCards; UpdateTitle; QueuePreview;
  SourceTools:=TPanel.Create(Self); SourceTools.Parent:=Self; SourceTools.Visible:=False;
  SourceTools.BevelOuter:=bvNone; SourceTools.Height:=32;
  SourceWrapButton.Parent:=SourceTools; SourceWrapButton.SetBounds(4,2,28,28);
  FPreviewPercent:=100;
  SourceGrip:=TPanel.Create(Self); SourceGrip.Name:='SourceResizeHandle'; SourceGrip.Parent:=Self; SourceGrip.Visible:=False;
  SourceGrip.Height:=12; SourceGrip.BevelOuter:=bvNone; SourceGrip.Caption:='────';
  SourceGrip.Cursor:=crVSplit; SourceGrip.Hint:='Drag to resize the source editor'; SourceGrip.ShowHint:=True;
  SourceGrip.OnMouseDown:=@SourceGripDown; SourceGrip.OnMouseMove:=@SourceGripMove; SourceGrip.OnMouseUp:=@SourceGripUp;
  SetupTools;
  FSourceFontPreference:=Editor.Font.Name;
  InitDocumentTabs; InitWorkspace; InitStatusBar; InitExtendedWorkspace;
  {$IFDEF LCLgtk3}Application.QueueAsyncCall(@SizeInitialWindow,0);{$ENDIF}
  for I:=1 to ParamCount do if Copy(ParamStr(I),1,1)<>'-' then LoadDocument(ExpandFileName(ParamStr(I)));
  {$IFDEF LCLgtk3}Application.AddOnKeyDownBeforeHandler(@GTKEditorArrow,False);{$ENDIF}
  Application.AddOnIdleHandler(@EditorIdle);
  Timer.Enabled:=True;
end;

destructor TMainForm.Destroy;
begin
  SourceCompletionContext:=nil;
  OnToolStatus:=nil; CancelToolJob;
  FLoading:=True; FLayoutBusy:=True;
  {$IFDEF LCLgtk3}Application.RemoveOnKeyDownBeforeHandler(@GTKEditorArrow);{$ENDIF}
  Application.RemoveOnIdleHandler(@EditorIdle);
  FreeAndNil(FSplitView);
  FreeAndNil(FPagedView);
  CancelTabUpdates(Ribbon);
  if Assigned(FormulaEditor) then FormulaEditor.CancelSelectionDrag;
  if Assigned(PreambleEditor) then PreambleEditor.CancelSelectionDrag;
  Application.RemoveAsyncCalls(Self);
  if Assigned(Timer) then Timer.Enabled:=False;
  DeferLargeFigures(False);
  FreeAndNil(Worker); FreeAndNil(FPDFWorker);
  FreeAndNil(FOutlines);
  if FPDFPath<>'' then DeleteFile(FPDFPath);
  SourceWrap:=nil;
  { Both source views and the wrap plugin live until the form is destroyed. }
  ClearDocumentSelection; FSourceParagraph.Free; FSelectionRegistry.Free; FSelectionContext.Free; FPreambleFields.Free;
  if QuickAccessBar<>nil then QuickAccessBar.OnResize:=nil;
  FQuickOrder.Free; FQuickCatalog.Free; FStatusCache.Free;
  if FSessions<>nil then begin StoreDocumentTab; FreeAndNil(FSessions); end
  else Document.Free;
  inherited Destroy;
end;

procedure TMainForm.UpdateTitle;
var DisplayName: string;
begin
  if FileName = '' then begin if PluginSourceActive then DisplayName:='Untitled.'+TOpenDocument(FSessions[FSessionIndex]).SourceExtension else DisplayName:='Untitled.tex'; end
  else DisplayName := ExtractFileName(FileName);
  if Modified then DisplayName := '* ' + DisplayName;
  Caption := DisplayName + ' — PasTeX';
  if FTextTabClose then DisplayName:=DisplayName+'   ×';
  if (FileTabs<>nil) and (FSessionIndex>=0) and (FSessionIndex<FileTabs.Tabs.Count) then FileTabs.Tabs[FSessionIndex]:=DisplayName;
end;

procedure TMainForm.ResetSelectionMarks(First:Integer; Last:Integer);
var I:Integer;
begin
  { The painted range may differ from the new drag or keyboard endpoints. }
  for I:=FMarkedFirst to Min(FMarkedAfter,Length(Cards))-1 do begin
    if (Last<First) or ((I<>First) and (I<>Last)) then FreeAndNil(Cards[I].SelectionModel);
    if Cards[I].Image<>nil then Cards[I].Image.SetSelection(nil);
    if Cards[I].Draft<>nil then Cards[I].Draft.ClearSourceSelection;
  end;
  FMarkedFirst:=First; FMarkedAfter:=Last+1;
end;

procedure TMainForm.ClearDocumentSelection;
begin
  FSelectionStartBlock:=-1; FSelectionEndBlock:=-1; FDocumentDragging:=False;
  ResetSelectionMarks;
end;

function TMainForm.PreviewContext:TTeXContext;
begin
  Result:=nil;
  if (FSessions<>nil) and (FSessionIndex>=0) and (FSessionIndex<FSessions.Count) then
    Result:=TOpenDocument(FSessions[FSessionIndex]).PreviewContext;
end;
function TMainForm.SelectionContext(const Directory:string):TTeXContext;
begin
  Result:=PreviewContext;
  if (Result<>nil) and Result.Matches(Document.ProjectSource(FProjectHeader,FProjectAfter),Directory,Engine.Text) then Exit;
  { A linked child or an edit awaiting refresh can have different offsets. }
  Result:=FSelectionContext;
  Result.Load(Document,Directory,Engine.Text,FProjectHeader,FProjectAfter);
end;
function TMainForm.SelectionCommands(Index:Integer):TMacroRegistry;
var Context:TTeXContext; Header,Declarations:string;
begin
  Result:=FSelectionRegistry;
  if (FSelectionRevision=Revision) and (FSelectionBlock=Index) then Exit;
  FreeAndNil(FSourceParagraph);
  Header:=FEffectivePreamble+LineEnding; Context:=PreviewContext;
  if Context<>nil then Declarations:=Context.DeclarationsBefore(Document,Index)
  else Declarations:=Document.DeclarationsBefore(Index);
  FSelectionHeader:=Header+Declarations;
  if Context<>nil then Context.LoadPreviewRegistry(Result,Header,Declarations,DocumentDirectory,Engine.Text)
  else Result.Load(FSelectionHeader,DocumentDirectory,Engine.Text);
  FSelectionRevision:=Revision; FSelectionBlock:=Index;
end;
function TMainForm.SelectionModelFor(Index:Integer):TParagraphSelection;
var Directory:string; Registry:TMacroRegistry;
begin
  if Cards[Index].SelectionModel=nil then begin
    if FMarkedAfter=0 then FMarkedFirst:=Index else FMarkedFirst:=Min(FMarkedFirst,Index);
    FMarkedAfter:=Max(FMarkedAfter,Index+1);
    Directory:=DocumentDirectory; Registry:=SelectionCommands(Index);
    Cards[Index].SelectionModel:=TParagraphSelection.Create(Document.Blocks[Index],FSelectionHeader,
      Cards[Index].LayoutXML,Cards[Index].Positions,Registry,Cards[Index].LayoutPage,
      Cards[Index].Preview.Width,Cards[Index].Preview.Height,Cards[Index].ImageWidth,Canvas,
      SelectionContext(Directory),Directory,Document.SourceOffset(Index,0)+ProjectDelta);
  end;
  Result:=Cards[Index].SelectionModel;
end;
procedure TMainForm.NormalizeParagraphSelection(Index:Integer; var A,B:Integer);
begin
  if (A=0) and (B=Length(Document.Blocks[Index])) then Exit;
  if (Index=ActiveBlock) and Editor.Visible then Exit;
  if (Index=ActiveBlock) and FormulaBox.Visible then FormulaEditor.NormalizeSelection(A,B)
  else if (Cards[Index].Draft<>nil) and Cards[Index].Draft.Visible then Cards[Index].Draft.NormalizeSelection(A,B)
  else SelectionModelFor(Index).Normalize(A,B);
end;
function TMainForm.ParagraphHitOffset(Index:Integer; P:TPoint):Integer;
var W,H:Integer;
begin
  if (Index=ActiveBlock) and FormulaBox.Visible then Result:=FormulaEditor.HitOffset(P.X,P.Y)
  else if (Cards[Index].Draft<>nil) and Cards[Index].Draft.Visible then Result:=Cards[Index].Draft.HitOffset(P.X,P.Y)
  else with Cards[Index] do begin
    { The selection map uses the requested zoom. The widget may still be
      showing the previous size when the click arrives. }
    if (Image<>nil) and Image.Visible then begin
      W:=Image.ClientWidth; H:=Image.ClientHeight;
      if (W>0) and (ImageWidth>0) and (W<>ImageWidth) then P.X:=Round(P.X*(ImageWidth/W));
      if (H>0) and (MeasuredHeight>0) and (H<>MeasuredHeight) then P.Y:=Round(P.Y*(MeasuredHeight/H));
    end;
    Result:=SelectionModelFor(Index).HitOffset(P.X,P.Y);
  end;
end;
function TMainForm.DocumentSelectionBounds(out A,AO,B,BO:Integer):Boolean;
var T,L,R:Integer;
begin
  A:=FSelectionStartBlock; AO:=FSelectionStartOffset;
  B:=FSelectionEndBlock; BO:=FSelectionEndOffset;
  Result:=(A>=0) and (B>=0) and (A<Length(Cards)) and (B<Length(Cards));
  if not Result then Exit;
  if (A>B) or ((A=B) and (AO>BO)) then
  begin T:=A; A:=B; B:=T; T:=AO; AO:=BO; BO:=T; end;
  Result:=(A<>B) or (AO<>BO);
  if Result then
  begin
    L:=AO; if A=B then R:=BO else R:=Length(Document.Blocks[A]);
    NormalizeParagraphSelection(A,L,R); AO:=L;
    if A=B then BO:=R
    else begin L:=0; R:=BO; NormalizeParagraphSelection(B,L,R); BO:=R; end;
  end;
end;

procedure TMainForm.UpdateDocumentSelection;
var A,AO,B,BO,I,L,R:Integer; Backwards:Boolean; Boxes:TSelectionRects;
begin
  if not DocumentSelectionBounds(A,AO,B,BO) then begin
    ResetSelectionMarks;
    if (FSelectionStartBlock=ActiveBlock) and (ActiveBlock>=0) then begin
      if Editor.Visible then SetEditorSelection(Editor,Document.Blocks[ActiveBlock],FSelectionStartOffset,FSelectionEndOffset)
      else FormulaEditor.SetSourceSelection(FSelectionStartOffset,FSelectionEndOffset);
    end;
    Exit;
  end;
  Backwards:=(FSelectionEndBlock<FSelectionStartBlock) or
    ((FSelectionEndBlock=FSelectionStartBlock) and (FSelectionEndOffset<FSelectionStartOffset));
  ResetSelectionMarks(A,B);
  for I:=A to B do begin
    { Offscreen paragraphs keep their selection in the document range.
      UpdatePreviewViewport paints it when their controls return. }
    if Cards[I].Image=nil then Continue;
    L:=0; R:=Length(Document.Blocks[I]); if I=A then L:=AO; if I=B then R:=BO;
    if (I=ActiveBlock) and Editor.Visible then begin
      if Backwards then SetEditorSelection(Editor,Document.Blocks[I],R,L)
      else SetEditorSelection(Editor,Document.Blocks[I],L,R);
    end else if (I=ActiveBlock) and FormulaBox.Visible then begin
      if Backwards then FormulaEditor.SetSourceSelection(R,L) else FormulaEditor.SetSourceSelection(L,R);
    end else if (Cards[I].Draft<>nil) and Cards[I].Draft.Visible then begin
      if Backwards then Cards[I].Draft.SetSourceSelection(R,L) else Cards[I].Draft.SetSourceSelection(L,R);
    end else begin
      if (I>A) and (I<B) then begin
        SetLength(Boxes,1); Boxes[0]:=Rect(0,0,Cards[I].Image.Width,Cards[I].Image.Height);
      end else Boxes:=SelectionModelFor(I).Rects(L,R);
      Cards[I].Image.SetSelection(Boxes);
    end;
  end;
end;

procedure TMainForm.PreviewMouseDown(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
var P:TPoint; Index,I,Offset:Integer; Inside:Boolean; Boxes:TSelectionRects;
begin
  if PluginSourceActive then begin
    if Editor.CanFocus then Editor.SetFocus;
    Exit;
  end;
  if not (Button in [mbLeft,mbRight]) then Exit;
  P:=TControl(Sender).ClientToScreen(Point(X,Y)); Index:=TControl(Sender).Tag;
  Offset:=ParagraphHitOffset(Index,Point(X,Y));
  if (Button=mbLeft) and (ssCtrl in Shift) and
    QueueLinkedFile(Document.Blocks[Index],Offset) then Exit;
  EquationMode:=True; EditBlock(Index);
  if not FormulaBox.Visible then LoadEquation;
  P:=FormulaEditor.ScreenToClient(P);
  if Button=mbLeft then begin
    if IsGeneratedTeXBlock(Document.Blocks[ActiveBlock]) then begin ClearDocumentSelection; FormulaEditor.BeginSelectionAt(P.X,P.Y,Shift); end
    else begin FormulaEditor.BeginSelectionAtSource(Offset,Shift); RevealVisualCaret; end;
  end
  else begin
    Inside:=False; Boxes:=FormulaEditor.SelectedRects;
    for I:=0 to High(Boxes) do Inside:=Inside or PtInRect(Boxes[I],P);
    if not Inside then begin ClearDocumentSelection; FormulaEditor.SetSourceCaret(Offset); RevealVisualCaret; end;
  end;
end;
procedure TMainForm.RevealVisualCaret;
begin
  if FPagedView<>nil then Exit;
  if not FormulaBox.Visible or (ActiveBlock<0) or (ActiveBlock>High(Cards)) then Exit;
  { Native allocations can still describe the previous paragraph after a
    mode switch. Use document coordinates to reveal the new source caret. }
  RevealDocumentPoint(FormulaEditor.CaretPoint+Cards[ActiveBlock].Panel.DocumentOrigin+
    Point(FormulaBox.Left+FormulaEditor.Left,FormulaBox.Top+FormulaEditor.Top));
end;

procedure TMainForm.RevealDocumentPoint(P:TPoint);
var X,Y:Integer;
begin
  X:=Scroll.HorzScrollBar.Position; Y:=Scroll.VertScrollBar.Position;
  Dec(P.X,X); Dec(P.Y,Y);
  if P.X<16 then Inc(X,P.X-16)
  else if P.X>Scroll.ClientWidth-24 then Inc(X,P.X-Scroll.ClientWidth+24);
  if P.Y<16 then Inc(Y,P.Y-16)
  else if P.Y>Scroll.ClientHeight-24 then Inc(Y,P.Y-Scroll.ClientHeight+24);
  SetPreviewScroll(Scroll,X,Y);
end;

procedure TMainForm.DocumentGesture(Sender:TObject; ScreenPoint:TPoint; Phase:Integer; Shift:TShiftState);
var Index,SavedX,SavedY,First,Last,Middle,DocumentY:Integer; P:TPoint;
begin
  if PluginSourceActive then Exit;
  if ActiveBlock<0 then Exit;
  SavedX:=Scroll.HorzScrollBar.Position; SavedY:=Scroll.VertScrollBar.Position;
  case Phase of
    0:begin
      if not (ssShift in Shift) or (FSelectionStartBlock<0) then
      begin ClearDocumentSelection; FSelectionStartBlock:=ActiveBlock; FSelectionStartOffset:=FormulaEditor.SourceCaret; end;
      FSelectionEndBlock:=ActiveBlock; FSelectionEndOffset:=FormulaEditor.SourceCaret;
      FDocumentDragging:=True;
    end;
    1:begin
      if not FDocumentDragging then Exit;
      P:=ScreenPoint-PreviewViewportOrigin(Scroll);
      { Drag selection scrolls only after the pointer leaves the viewport. }
      if P.Y<0 then SetPreviewScroll(Scroll,SavedX,SavedY-18)
      else if P.Y>Scroll.ClientHeight then SetPreviewScroll(Scroll,SavedX,SavedY+18);
      SavedY:=Scroll.VertScrollBar.Position;
      DocumentY:=P.Y+SavedY; First:=0; Last:=High(Cards);
      while First<Last do begin
        Middle:=First+(Last-First) div 2;
        { Native GTK allocations can retain the preceding card's old height.
          Paragraph starts belong to the document layout and stay consistent. }
        if DocumentY<Cards[Middle+1].DocumentTop then Last:=Middle
        else First:=Middle+1;
      end;
      Index:=Last;
      if Index<0 then Exit;
      if Index=ActiveBlock then P:=FormulaEditor.ScreenToClient(ScreenPoint)
      else if (Cards[Index].Draft<>nil) and Cards[Index].Draft.Visible then P:=Cards[Index].Draft.ScreenToClient(ScreenPoint)
      else P:=PreviewImageAt(Index).ScreenToClient(ScreenPoint);
      FSelectionEndBlock:=Index; FSelectionEndOffset:=ParagraphHitOffset(Index,P);
    end;
    2:FDocumentDragging:=False;
    3:begin FSelectionEndBlock:=ActiveBlock; FSelectionEndOffset:=FormulaEditor.SourceCaret; end;
    4:begin
      FDocumentDragging:=False; FSelectionStartBlock:=ActiveBlock; FSelectionEndBlock:=ActiveBlock;
      FormulaEditor.GetSourceSelection(FSelectionStartOffset,FSelectionEndOffset);
    end;
  end;
  UpdateDocumentSelection;
  if Phase<>3 then begin
    if Phase=2 then VisualSelectionChanged(FormulaEditor);
    SetPreviewScroll(Scroll,SavedX,SavedY);
  end;
end;

function TMainForm.SelectedDocumentText(ForClipboard:Boolean):string;
var A,AO,B,BO:Integer;
  function Fragment(I,L,R:Integer):string;
  var Root:TMathNode; Source:string;
  begin
    if L>=R then Exit('');
    Source:=Document.Blocks[I];
    if (L=0) and (R=Length(Source)) then Exit(Source);
    Root:=ParseParagraph(Source,SelectionCommands(I));
    try
      if ForClipboard then Result:=BodyClipboardFragment(Root,Source,L,R)
      else Result:=ProseFragment(Root,Source,L,R);
    finally Root.Free; end;
  end;
begin
  if not DocumentSelectionBounds(A,AO,B,BO) then Exit('');
  if A=B then Exit(Fragment(A,AO,BO));
  Result:=Document.SourceWith(Fragment(A,AO,Length(Document.Blocks[A])),Fragment(B,0,BO),A+1,B);
end;

procedure TMainForm.ReplaceDocumentSelection(const Value:string);
var A,AO,B,BO,I,Offset,Index:Integer; Parts:TTeXDocument; Joined:string; Root:TMathNode;
begin
  if not DocumentSelectionBounds(A,AO,B,BO) then Exit;
  RecordVisualEdit;
  Root:=ParseParagraph(Document.Blocks[A],SelectionCommands(A));
  try Joined:=ProseFragment(Root,Document.Blocks[A],0,AO)+Value; finally Root.Free; end;
  Offset:=Length(Joined); Index:=A;
  Root:=ParseParagraph(Document.Blocks[B],SelectionCommands(B));
  try Joined:=Joined+ProseFragment(Root,Document.Blocks[B],BO,Length(Document.Blocks[B])); finally Root.Free; end;
  Parts:=TTeXDocument.Create;
  try
    Parts.Parse(Joined);
    if (Parts.Preamble<>'') or (Parts.Ending<>'') then
    begin Parts.Blocks.Clear; Parts.Blocks.Add(Joined); end;
    if Parts.Blocks.Count=0 then Parts.Blocks.Add('');
    for I:=B downto A do Document.Blocks.Delete(I);
    for I:=0 to Parts.Blocks.Count-1 do Document.Blocks.Insert(A+I,Parts.Blocks[I]);
    while (Index<A+Parts.Blocks.Count-1) and (Offset>Length(Document.Blocks[Index])) do
    begin Dec(Offset,Length(Document.Blocks[Index])); Inc(Index); end;
  finally Parts.Free; end;
  BuildCards; EditBlock(Index); FormulaEditor.SetSourceCaret(Offset);
  Modified:=True; UpdateTitle; QueuePreview;
end;

procedure TMainForm.DocumentText(Sender:TObject; const Value:string; var Handled:Boolean);
var A,AO,B,BO:Integer;
begin
  if DocumentSelectionBounds(A,AO,B,BO) and (A<>B) then
  begin
    if Value='{' then ReplaceDocumentSelection('{'+SelectedDocumentText+'}')
    else ReplaceDocumentSelection(StringReplace(Value,'%','\%',[rfReplaceAll]));
    Handled:=True;
  end
  else if not FDocumentDragging then ClearDocumentSelection;
end;

procedure TMainForm.DocumentKey(Sender:TObject; Key:Word; Shift:TShiftState; var Handled:Boolean);
var A,AO,B,BO,Index,Offset:Integer; Cross,Selecting:Boolean; P:TPoint; Pasted:string;
begin
  if (FPagedView<>nil) or not FormulaBox.Visible or (ActiveBlock<0) then Exit;
  Cross:=(FSelectionStartBlock<>FSelectionEndBlock) and DocumentSelectionBounds(A,AO,B,BO) and (A<>B);
  if not Cross and FormulaEditor.EditingTable and (ssShift in Shift) and (Key in [VK_UP,VK_DOWN]) then begin
    if FSelectionStartBlock<0 then begin FSelectionStartBlock:=ActiveBlock; FSelectionStartOffset:=FormulaEditor.SourceCaret; end;
    Exit;
  end;
  if (ssCtrl in Shift) and not (Key in [VK_LEFT,VK_RIGHT]) then
  begin
    if Key in [VK_HOME,VK_END] then begin
      if FSelectionStartBlock>=0 then A:=Document.SourceOffset(FSelectionStartBlock,FSelectionStartOffset)
      else begin FormulaEditor.GetSourceSelection(A,B); A:=Document.SourceOffset(ActiveBlock,A); end;
      B:=Document.BodyCaretLimit(Key=VK_END);
      ClearDocumentSelection; Document.LocateOffset(B,Index,Offset); EditBlock(Index);
      Document.LocateOffset(B,Index,Offset); FormulaEditor.SetSourceCaret(Offset);
      if ssShift in Shift then begin
        Document.LocateOffset(A,FSelectionStartBlock,FSelectionStartOffset);
        FSelectionEndBlock:=Index; FSelectionEndOffset:=Offset; UpdateDocumentSelection;
      end;
      RevealVisualCaret; Handled:=True; Exit;
    end;
    if Key=VK_A then
    begin
      ClearDocumentSelection; FSelectionStartBlock:=0; FSelectionStartOffset:=0;
      FSelectionEndBlock:=High(Cards); FSelectionEndOffset:=Length(Document.Blocks[High(Cards)]);
      UpdateDocumentSelection; Handled:=True; Exit;
    end;
    if Cross then
      case Key of
        VK_C,VK_X:begin WriteVisualClipboard(SelectedDocumentText,SelectedDocumentText(True)); if Key=VK_X then ReplaceDocumentSelection(''); Handled:=True; end;
        VK_V:begin
          Handled:=True; Pasted:=ReadBodyClipboard;
          if Pasted<>'' then ReplaceDocumentSelection(Pasted);
        end;
      end;
    Exit;
  end;
  if Cross and (Key in [VK_BACK,VK_DELETE,VK_RETURN]) then
  begin
    if Key=VK_RETURN then ReplaceDocumentSelection(LineEnding+LineEnding) else ReplaceDocumentSelection('');
    Handled:=True; Exit;
  end;
  Selecting:=(ssShift in Shift) and (Key in [VK_LEFT,VK_RIGHT,VK_UP,VK_DOWN,VK_HOME,VK_END]);
  if Selecting then
  begin
    if FSelectionStartBlock<0 then
    begin FSelectionStartBlock:=ActiveBlock; FSelectionStartOffset:=FormulaEditor.SourceCaret; end;
    if Cross and (FSelectionEndBlock<>ActiveBlock) then
    begin EditBlock(FSelectionEndBlock); FormulaEditor.SetSourceCaret(FSelectionEndOffset); end;
    Index:=ActiveBlock; Offset:=FormulaEditor.SourceCaret;
    if (Key=VK_LEFT) and (Trim(Copy(Document.Blocks[Index],1,Offset))='') and (Index>0) then
    begin Dec(Index); Offset:=Length(TrimRight(Document.Blocks[Index])); end
    else if (Key=VK_RIGHT) and (Trim(Copy(Document.Blocks[Index],Offset+1,MaxInt))='') and (Index<High(Cards)) then
    begin Inc(Index); Offset:=0; end;
    if (Index=ActiveBlock) and (Key in [VK_UP,VK_DOWN]) then
    begin
      P:=FormulaEditor.CaretPoint;
      if not FormulaEditor.MoveVertical(IfThen(Key=VK_UP,-1,1)) then begin
        if (Key=VK_UP) and (Index>0) then begin
          Dec(Index); EditBlock(Index); P.Y:=FormulaEditor.PreferredHeight-1;
          FormulaEditor.HitOffset(P.X,P.Y);
        end else if (Key=VK_DOWN) and (Index<High(Cards)) then begin
          Inc(Index); EditBlock(Index); FormulaEditor.HitOffset(P.X,0);
        end;
      end;
      FSelectionEndBlock:=ActiveBlock; FSelectionEndOffset:=FormulaEditor.SourceCaret;
      UpdateDocumentSelection; Handled:=True; Exit;
    end;
    if Index<>ActiveBlock then
    begin
      EditBlock(Index); FormulaEditor.SetSourceCaret(Offset);
      FSelectionEndBlock:=ActiveBlock; FSelectionEndOffset:=Offset;
      UpdateDocumentSelection; Handled:=True;
    end;
  end
  else if Key in [VK_LEFT,VK_RIGHT,VK_UP,VK_DOWN,VK_HOME,VK_END,VK_BACK,VK_DELETE] then
  begin
    if Cross then
    begin
      if Key in [VK_LEFT,VK_UP,VK_HOME] then begin Index:=A; Offset:=AO; end
      else begin Index:=B; Offset:=BO; end;
      ClearDocumentSelection; EditBlock(Index); FormulaEditor.SetSourceCaret(Offset); Handled:=True;
    end else ClearDocumentSelection;
  end;
end;

procedure TParagraphCard.ApplyBounds;
begin
  if (Panel=nil) or (MeasuredHeight=0) then Exit;
  if Image.Visible and (ImageWidth>0) then Image.SetBounds(ImageLeft,0,ImageWidth,MeasuredHeight);
  Panel.SetDocumentBounds(DocumentLeft,DocumentTop,PanelWidth,MeasuredHeight);
end;

procedure TParagraphCard.Detach;
begin
  FreeAndNil(SelectionModel);
  if Panel=nil then Exit;
  Preview:=Image.SaveContent;
  FreeAndNil(Panel); Image:=nil; Draft:=nil;
end;

function TMainForm.PreviewImageAt(Index:Integer):TPreviewImage;
begin
  if (Index<0) or (Index>High(Cards)) then Exit(nil);
  with Cards[Index] do begin
    if Image<>nil then Exit(Image);
    { Viewport panels come and go on every long scroll. Keep component
      notifications local to the viewport instead of the entire ribbon. }
    Panel:=TPreviewPanel.Create(Scroll);
    Panel.Visible:=False; Panel.Parent:=Scroll; Panel.BevelOuter:=bvNone;
    Panel.Color:=PaperColor; Panel.ParentBackground:=False; Panel.OnClick:=@CardClick;
    Panel.Cursor:=crHandPoint; Panel.Tag:=Index;
    Image:=TPreviewImage.Create(Panel);
    with Image do begin
      Parent:=Panel; Tag:=Index; OnMouseDown:=@PreviewMouseDown; OnDblClick:=@PreviewDoubleClick;
      PopupMenu:=EditPopup; Cursor:=crIBeam;
    end;
    Image.RestoreContent(Preview);
    if Preview.Width>0 then Image.Surface.SetSourceGraphics(SourceKey);
    ApplyBounds;
    Result:=Image;
  end;
end;

procedure TMainForm.BuildCards;
var I,J,K: Integer; Old: array of TParagraphCard; Used: array of Boolean;
    NextCard:array of Integer; Reuse:TStringList; Context,SourceKey:string;
begin
  FReblockQueued:=False; FreeAndNil(FSourceParagraph);
  Reuse:=TParagraphKeys.Create; Reuse.Duplicates:=dupAccept;
  Scroll.DisableAlign;
  try
  FScaleClamped:=False;
  { Release capture before reparenting destroys a native editor handle. GTK3
    cannot release a grab through the widget after its handle is destroyed. }
  if Assigned(FormulaEditor) then FormulaEditor.CancelSelectionDrag;
  ClearDocumentSelection;
  if SourceTools<>nil then begin SourceTools.Visible:=False; SourceTools.Parent:=Self; end;
  if SourceGrip<>nil then begin SourceGrip.Visible:=False; SourceGrip.Parent:=Self; end;
  Editor.Visible := False; Editor.Parent := Self;
  FormulaBox.Visible := False; FormulaBox.Parent := Self;
  ActiveBlock := -1; FPreambleEditing:=False;
  UpdateContextTabs(False,False,False,False);
  Old := Cards; SetLength(Cards,0); FViewportAfter:=-1;
  SetLength(Used,Length(Old));
  SetLength(Cards,Document.Blocks.Count);
  Context := FileName + #0 + Document.Preamble + #0 + Engine.Text;
  if Context=CacheContext then begin
    { Sort once, then link equal sources in their original document order.
      Rebuilding after a source edit must not rescan every old paragraph. }
    for J:=0 to High(Old) do Reuse.Add(Old[J].SourceKey);
    Reuse.Sorted:=True; SetLength(NextCard,Length(Old));
    for J:=High(Old) downto 0 do begin
      Reuse.Find(Old[J].SourceKey,K); NextCard[J]:=PtrInt(Reuse.Objects[K])-1;
      Reuse.Objects[K]:=TObject(PtrInt(J+1));
    end;
  end;
  for I := 0 to High(Cards) do
  begin
    { Match by source, not index: insertions and deletions do not discard other images. }
    SourceKey:=Document.Blocks[I];
    if (Context=CacheContext) and Reuse.Find(SourceKey,K) then begin
      J:=PtrInt(Reuse.Objects[K])-1;
      if J>=0 then begin
        Cards[I]:=Old[J]; Used[J]:=True; Reuse.Objects[K]:=TObject(PtrInt(NextCard[J]+1));
      end;
    end;
    Cards[I].SourceKey := SourceKey;
    if Length(Cards)<=EagerPreviewLimit then PreviewImageAt(I);
    if Cards[I].Panel=nil then Continue;
    Cards[I].Panel.Tag := I; Cards[I].Image.Tag := I;
    if Cards[I].Draft<>nil then Cards[I].Draft.Tag:=I;
    Cards[I].Image.Visible := True;
  end;
  for J := 0 to High(Old) do if not Used[J] then begin Old[J].SelectionModel.Free; Old[J].Panel.Free; end;
  CacheContext := Context;
  RefreshPreambleEditor; UpdateLinkedBoundaries; UpdatePreviewCards(1);
  FPreambleEditing:=Document.PreambleOnly;
  LayoutCards(nil);
  finally Reuse.Free; Scroll.EnableAlign; end;
end;

function TMainForm.CapturePreviewAnchor:TPreviewAnchor;
var I,Y,First,After:Integer;
begin
  Result:=Default(TPreviewAnchor); Result.Block:=-1; Result.Horizontal:=Scroll.HorzScrollBar.Position;
  Y:=Scroll.VertScrollBar.Position; Result.Position:=Y;
  PreviewCardRange(Y,Y,First,After);
  for I:=First to After-1 do begin
    if Cards[I].DocumentBottom>Y then begin
      Result.Block:=I; Result.Offset:=(Y-Cards[I].DocumentTop)/Max(1,Cards[I].MeasuredHeight); Break;
    end;
  end;
  if (ActiveBlock>=0) and FormulaBox.Visible and not FormulaEditor.MouseSelecting then begin
    I:=Cards[ActiveBlock].DocumentTop+FormulaBox.Top+FormulaEditor.CaretPoint.Y-Y;
    if (I>=0) and (I<Scroll.ClientHeight) then begin
      Result.Block:=ActiveBlock; Result.CaretY:=I; Result.UseCaret:=True;
    end;
  end;
end;
procedure TMainForm.RestorePreviewAnchor(const Anchor:TPreviewAnchor);
var Y:Integer;
begin
  Y:=Anchor.Position;
  if (Anchor.Block>=0) and (Anchor.Block<Length(Cards)) then begin
    Y:=Cards[Anchor.Block].DocumentTop;
    if Anchor.UseCaret and (Anchor.Block=ActiveBlock) and FormulaBox.Visible then
      Inc(Y,FormulaBox.Top+FormulaEditor.CaretPoint.Y-Anchor.CaretY)
    else Inc(Y,Round(Anchor.Offset*Max(1,Cards[Anchor.Block].MeasuredHeight)));
  end;
  FScaleClamped:=False;
  SetPreviewScroll(Scroll,Anchor.Horizontal,Y);
  TrimPreviewCaches;
end;
procedure TMainForm.LayoutCards(Sender: TObject);
begin LayoutPreview(nil); end;

procedure TMainForm.LayoutPreview(Keep:PPreviewAnchor; Measuring:Boolean);
var I,J,Y,W,H,IW,LayoutWidth,DocumentWidth,LeftMargin,SavedPosition,SavedHorizontal,Columns,VisualLines,Anchor:Integer;
    Zoom,Ratio,AnchorOffset:Double; ScaleChanged,BoundsReady,KeepEnd:Boolean;
    CardWidth,BlockWidth,PanelWidth,BodyLeft,ContentRight:Integer; PaperWidth,PaperHeight:Double; PDFBlock:Boolean;
begin
  if (FPagedView<>nil) or (FSplitView<>nil) then Exit;
  if not Assigned(Scroll) or FLayoutBusy then Exit;
  if FDocumentDragging or ((FormulaEditor<>nil) and FormulaEditor.MouseSelecting) then Exit;
  FLayoutBusy:=True; BoundsReady:=False;
  SavedPosition:=Scroll.VertScrollBar.Position; SavedHorizontal:=Scroll.HorzScrollBar.Position;
  { A last paragraph can grow as its estimate is replaced by its real height.
    Follow the bottom only for a reader already at the end of a scrollable file. }
  KeepEnd:=(Measuring or ((Keep<>nil) and not Keep^.UseCaret)) and (SavedPosition>0) and
    (SavedPosition>=Scroll.VertScrollBar.Range-Scroll.ClientHeight);
  Scroll.DisableAlign;
  try
    { Keep document positions separate from the scrollbox's shifted children.
      Resetting the scrollbar here moves every native child twice per scroll. }
    { Reserve the vertical scrollbar when scaling, even while it is hidden.
      Otherwise showing it can shrink a nearly fitting document enough to
      hide it again, endlessly alternating editor bounds in LCL layout. }
    LayoutWidth:=PreviewLayoutWidth(Scroll);
    DocumentWidth:=DocumentPreviewWidth(FEffectivePreamble);
    Zoom:=PreviewGeometry(LayoutWidth,DocumentWidth,W);
    LeftMargin:=Max(16,(Scroll.ClientWidth-W) div 2);
    ScaleChanged:=(FLayoutZoom>0) and not SameValue(Zoom,FLayoutZoom,0.000001);
    Ratio:=1; Anchor:=-1; AnchorOffset:=0;
    if ScaleChanged then begin
      Ratio:=Zoom/FLayoutZoom;
      { Anchor the top of the viewport to the same paragraph, rather than to
        a pixel offset from the old scale. Native widget heights can still
        describe a previous allocation, so use the measured document heights. }
      if FScaleClamped and (SavedPosition=FClampPosition) and (ActiveBlock=FClampBlock) and
         (FClampAnchor>=0) and (FClampAnchor<Length(Cards)) then begin
        Anchor:=FClampAnchor; AnchorOffset:=FClampOffset;
      end else
        for I:=0 to High(Cards) do
          if Cards[I].DocumentTop+Max(1,Cards[I].MeasuredHeight)>SavedPosition then begin
            Anchor:=I; AnchorOffset:=(SavedPosition-Cards[I].DocumentTop)/Max(1,Cards[I].MeasuredHeight); Break;
          end;
      SavedPosition:=16+Round((SavedPosition-16)*Ratio); SavedHorizontal:=Round(SavedHorizontal*Ratio);
    end;
    Y:=16; ContentRight:=W+2*LeftMargin;
    if PreambleEditor<>nil then begin
      if PreambleAvailable and not PluginSourceActive and not Document.PreambleOnly and not FPreviewOnly then begin
        FPreambleToggle.SetDocumentBounds(LeftMargin+12,Y,W-24,28); Inc(Y,32);
      end;
      PreambleEditor.Visible:=PreambleContentVisible;
      if PreambleContentVisible then begin
        IW:=Min(W-24,Round(DocumentWidth*Zoom)); PreambleEditor.PreviewZoom:=Zoom; PreambleEditor.Width:=IW;
        H:=PreambleEditor.PreferredHeight;
        FPreamblePanel.SetDocumentBounds(LeftMargin+(W-IW) div 2,Y,IW,H);
        PreambleEditor.SetBounds(0,0,IW,H); Inc(Y,H+8);
      end;
    end;
    if FBodySeparator<>nil then begin
      FBodySeparator.Visible:=not Document.PreambleOnly and not FPreviewOnly and
        PreambleContentVisible;
      if FBodySeparator.Visible then begin
        FBodySeparator.SetDocumentBounds(LeftMargin+12,Y,W-24,28); Inc(Y,36);
      end;
    end;
    if SourceTools<>nil then SourceTools.Visible:=Editor.Visible and not PluginSourceActive;
    if SourceGrip<>nil then SourceGrip.Visible:=Editor.Visible and not PluginSourceActive;
    for I:=0 to High(Cards) do
    begin
      PlaceLinkedBoundaries(I,False,Y,LeftMargin+12,W-24);
      if Cards[I].Folded then begin
        Cards[I].DocumentTop:=Y; Cards[I].DocumentBottom:=Y; Cards[I].MeasuredHeight:=0;
        PlaceLinkedBoundaries(I,True,Y,LeftMargin+12,W-24); Continue;
      end;
      { A detached paragraph retains its measured height. A scroll changes
        its document origin, but leaves its width and contents intact. }
      if (Cards[I].Panel=nil) and (Cards[I].MeasuredHeight>0) and not ScaleChanged and
         (Cards[I].PanelWidth=W) and (Cards[I].Preview.Width=0) then begin
        Cards[I].DocumentLeft:=LeftMargin; Cards[I].DocumentTop:=Y;
        Inc(Y,Cards[I].MeasuredHeight); Cards[I].DocumentBottom:=Y;
        PlaceLinkedBoundaries(I,True,Y,LeftMargin+12,W-24);
        Continue;
      end;
      PDFBlock:=BlockStartsWith(Document.Blocks[I],'includepdf');
      BlockWidth:=DocumentWidth; CardWidth:=W;
      if PDFBlock then begin
        DocumentPaperSize(FEffectivePreamble,PaperWidth,PaperHeight);
        BlockWidth:=Max(1,Round((PaperWidth+12)*120/72.27));
        CardWidth:=Max(W,Min(LayoutWidth-32,Round(BlockWidth*Zoom)+24));
      end;
      BodyLeft:=(CardWidth-Min(CardWidth-24,Round(BlockWidth*Zoom))) div 2;
      if FFitWidth and not PDFBlock then BodyLeft:=12+Round(FPreviewMarginLeft*Zoom);
      H:=Cards[I].MeasuredHeight;
      { An unmeasured paragraph has a natural size at 100%. A transient
        initial window width must never multiply this estimate on resize. }
      if (H=0) or (ScaleChanged and Cards[I].Estimated) then begin
        H:=Max(28,Round((24+Max(1,(UTF8Length(Document.Blocks[I])+79) div 80)*22)*Zoom));
        Cards[I].Estimated:=True;
      end else if ScaleChanged then H:=Max(28,Round(H*Ratio));
      if (I=ActiveBlock) and FormulaBox.Visible then
      begin
        IW:=Min(CardWidth-24,Round(BlockWidth*Zoom));
        FormulaEditor.PreviewZoom:=Zoom;
        FormulaEditor.TextAreaWidth:=IW; FormulaEditor.Width:=IW;
        H:=FormulaEditor.PreferredHeight;
        Cards[I].Estimated:=False;
        FormulaEditor.SetBounds(0,0,FormulaEditor.PreferredWidth,H);
        FormulaBox.SetBounds(BodyLeft-FormulaEditor.MarginLeft,0,FormulaEditor.PreferredWidth,H);
      end
      else if (I=ActiveBlock) and Editor.Visible then
      begin
        Cards[I].Panel.Width:=W; Editor.Width:=W;
        if (Editor=WrappedEditor) and Assigned(SourceWrap) then
        begin
          SourceWrap.ValidateAll;
          { Include gutter, padding and the native scrollbar in wrap estimates.
            The plugin map may still describe the previous control width. }
          Columns:=Max(1,(W-Editor.Gutter.Width-GetSystemMetrics(SM_CXVSCROLL)-12) div Max(1,Editor.CharWidth));
          VisualLines:=0;
          for J:=0 to Editor.Lines.Count-1 do Inc(VisualLines,Max(1,(UTF8Length(StringReplace(Editor.Lines[J],#9,StringOfChar(' ',Editor.TabWidth),[rfReplaceAll]))+Columns-1) div Columns));
          if SourceWrap.WrapColumn>=Max(2,Columns div 2) then
            VisualLines:=Max(VisualLines,TSourceEditorAccess(Editor).TextView.ViewedCount)
          else if not FSourceLayoutQueued then begin
            { GTK3 can report a one-column viewport while reparenting. Wait
              until native allocation completes before trusting its wrap map. }
            FSourceLayoutQueued:=True; Application.QueueAsyncCall(@SourceLayoutReady,0);
          end;
          H:=Max(1,VisualLines)*Max(1,Editor.LineHeight)+12;
        end
        else H:=Max(1,Editor.Lines.Count)*Max(1,Editor.LineHeight)+8;
        if not SourceWrapMenuItem.Checked then Inc(H,GetSystemMetrics(SM_CYHSCROLL));
        H:=Max(Editor.LineHeight*3+12,H);
        if FSourceHeight>0 then H:=Max(Editor.LineHeight*3+12,FSourceHeight);
        H:=Min(H,30000); { LCL child coordinates use signed 16-bit positions. }
        SourceGrip.Parent:=Cards[I].Panel; SourceGrip.Align:=alBottom; SourceGrip.Visible:=True;
        Inc(H,SourceGrip.Height); Cards[I].Estimated:=False;
        if SourceTools<>nil then begin
          SourceTools.Parent:=Cards[I].Panel; SourceTools.Align:=alTop; SourceTools.Visible:=True;
          SourceTools.Top:=0; Inc(H,SourceTools.Height);
        end;
      end
      else if (Cards[I].Draft<>nil) and Cards[I].Draft.Visible then begin
        IW:=Min(CardWidth-24,Round(BlockWidth*Zoom)); Cards[I].Draft.PreviewZoom:=Zoom;
        Cards[I].Draft.TextAreaWidth:=IW; Cards[I].Draft.Width:=IW;
        if ((FPreviewLayoutDeadline=0) or (GetTickCount64<FPreviewLayoutDeadline) or not Cards[I].Draft.LayoutPending) and
           ((Length(Cards)<=EagerPreviewLimit) or (I=ActiveBlock) or
           ((Y+H>=SavedPosition) and (Y<=SavedPosition+Scroll.ClientHeight))) then begin
          H:=Cards[I].Draft.PreferredHeight; Cards[I].Estimated:=False;
        end;
        Cards[I].Draft.SetBounds(BodyLeft-Cards[I].Draft.MarginLeft,0,Cards[I].Draft.PreferredWidth,H);
      end
      else if Cards[I].Preview.Width>0 then
      begin
        IW:=Round(Cards[I].Preview.Width*Zoom);
        if PDFBlock then IW:=Min(IW,CardWidth-24);
        H:=Round(Cards[I].Preview.Height*IW/Cards[I].Preview.Width);
        Cards[I].Estimated:=False;
        if IW<>Cards[I].ImageWidth then FreeAndNil(Cards[I].SelectionModel);
        Cards[I].ImageWidth:=IW;
        if PDFBlock then Cards[I].ImageLeft:=(CardWidth-IW) div 2
        else Cards[I].ImageLeft:=BodyLeft+Max(0,(Round(BlockWidth*Zoom)-IW) div 2);
      end;
      Cards[I].MeasuredHeight:=H;
      Cards[I].DocumentTop:=Y; Cards[I].DocumentBottom:=Y+H;
      if I=Anchor then SavedPosition:=Y+Round(AnchorOffset*H);
      PanelWidth:=CardWidth;
      if (I=ActiveBlock) and FormulaBox.Visible then PanelWidth:=Max(PanelWidth,FormulaBox.Left+FormulaBox.Width)
      else if (Cards[I].Draft<>nil) and Cards[I].Draft.Visible then
        PanelWidth:=Max(PanelWidth,Cards[I].Draft.Left+Cards[I].Draft.Width)
      else if Cards[I].Preview.Width>0 then PanelWidth:=Max(PanelWidth,Cards[I].ImageLeft+Cards[I].ImageWidth+12);
      if CardWidth=W then Cards[I].DocumentLeft:=LeftMargin
      else Cards[I].DocumentLeft:=Max(16,(Scroll.ClientWidth-CardWidth) div 2);
      Cards[I].PanelWidth:=PanelWidth;
      Cards[I].ApplyBounds;
      ContentRight:=Max(ContentRight,Cards[I].DocumentLeft+PanelWidth+16);
      Inc(Y,H);
      PlaceLinkedBoundaries(I,True,Y,LeftMargin+12,W-24);
    end;
    { Keep Range >= Page even for a short document: native focus and mouse
      scrolling must not move children when the scrollbar is hidden. }
    Scroll.VertScrollBar.Range:=Max(Y+16,Scroll.ClientHeight);
    Scroll.VertScrollBar.Page:=Max(1,Scroll.ClientHeight);
    Scroll.HorzScrollBar.Visible:=ContentRight>Scroll.ClientWidth;
    Scroll.HorzScrollBar.Range:=Max(ContentRight,Scroll.ClientWidth);
    Scroll.HorzScrollBar.Page:=Max(1,Scroll.ClientWidth); Scroll.HorzScrollBar.Tracking:=True;
    FLayoutZoom:=Zoom; BoundsReady:=True;
  finally
    try
      Scroll.EnableAlign;
      { Restore the reading position before evicting offscreen controls.
        The old pixel offset can now point several paragraphs away. }
      if BoundsReady and KeepEnd then SetPreviewScroll(Scroll,SavedHorizontal,Scroll.VertScrollBar.Range)
      else if BoundsReady and (Keep<>nil) then RestorePreviewAnchor(Keep^)
      else SetPreviewScroll(Scroll,SavedHorizontal,SavedPosition);
      if ScaleChanged and (Keep=nil) then begin
        { A transient native allocation can make the whole document fit and
          clamp scrolling to zero. Retain its logical anchor for the next size. }
        FScaleClamped:=(Anchor>=0) and (SavedPosition>Scroll.VertScrollBar.Position+1);
        FClampAnchor:=Anchor; FClampOffset:=AnchorOffset; FClampPosition:=Scroll.VertScrollBar.Position; FClampBlock:=ActiveBlock;
      end;
      if BoundsReady then UpdatePreviewViewport else FViewportAfter:=-1;
    finally FLayoutBusy:=False; end;
  end;
  if FFitWidth then begin
    FUpdatingZoom:=True;
    try StatusZoom.Position:=PreviewScalePercent; StatusZoomLabel.Caption:=IntToStr(PreviewScalePercent)+'%';
    finally FUpdatingZoom:=False; end;
  end;
end;

procedure TMainForm.PreviewCardRange(FirstY,LastY:Integer; out First,After:Integer);
var L,R,M:Integer;
begin
  { Bounds are published together by LayoutCards, so both edges are ordered. }
  L:=0; R:=Length(Cards);
  while L<R do begin
    M:=L+(R-L) div 2;
    if Cards[M].DocumentBottom<FirstY then L:=M+1 else R:=M;
  end;
  First:=L; R:=Length(Cards);
  while L<R do begin
    M:=L+(R-L) div 2;
    if Cards[M].DocumentTop<=LastY then L:=M+1 else R:=M;
  end;
  After:=L;
end;

function TMainForm.UpdatePreviewViewport:Boolean;
var I,First,After,ScrollTop,ViewHeight,Y:Integer; Freed,NeedDraft,Attached:Boolean;
  procedure UpdateCard(Index:Integer);
  var ShowCard,OnScreen:Boolean;
  begin
    with Cards[Index] do begin
      ShowCard:=not Folded and ((Index=ActiveBlock) or ((Index>=First) and (Index<After)));
      OnScreen:=(DocumentBottom>=ScrollTop) and (DocumentTop<=ScrollTop+ViewHeight);
      if Panel=nil then begin
        if not ShowCard then Exit;
        { Keep the opening card available immediately. Create other empty
          cards with their first draft, inside the layout budget. }
        if (Index<>ActiveBlock) and (Preview.Width=0) and (Length(Cards)>EagerPreviewLimit) then begin
          if not OnScreen then Exit;
          if Index>0 then begin NeedDraft:=True; Exit; end;
        end;
        PreviewImageAt(Index); Attached:=True;
      end;
      if ShowCard then Panel.SyncScrollPosition;
      Panel.Visible:=ShowCard;
      if ShowCard and OnScreen and (Index<>ActiveBlock) and
         (not FPermanentAvailable or PartlyFolded or (Image.PreviewWidth=0) or BlockStartsWith(SourceKey,'appendix')) and
         ((Draft=nil) or Draft.LayoutPending) then NeedDraft:=True;
      if ShowCard then Exit;
      Freed:=Freed or (Draft<>nil) or Panel.HandleAllocated;
      FreeAndNil(Draft);
      { The paragraph editor and source tools can still belong to a hidden
        panel during a mode switch. Only discard panels owning just the image. }
      if (Length(Cards)>EagerPreviewLimit) and (Panel.ControlCount=1) then Detach
      else begin FreeAndNil(SelectionModel); Image.ReleaseRenderCache; Panel.ReleaseNativeCache; end;
    end;
  end;
  function OutsideRange(Index:Integer):Boolean;
  begin Result:=(Index<First) or (Index>=After); end;
begin
  ScrollTop:=Scroll.VertScrollBar.Position; ViewHeight:=Scroll.ClientHeight;
  { GTK can report a zero-sized viewport between showing the form and the
    first allocation. Wait for resize before discarding paragraph controls. }
  if (ViewHeight<=0) or (Scroll.ClientWidth<=0) then begin
    FViewportAfter:=-1; Exit(False);
  end;
  PreviewCardRange(ScrollTop-ViewHeight,ScrollTop+2*ViewHeight,First,After);
  Freed:=False; NeedDraft:=False; Attached:=False;
  Scroll.DisableAlign;
  try
    UpdatePreambleVisibility(ScrollTop);
    for I:=0 to High(FLinkedBoundaryPanels) do begin
      Y:=FLinkedBoundaryPanels[I].DocumentOrigin.Y-ScrollTop;
      FLinkedBoundaryPanels[I].SyncScrollPosition;
      FLinkedBoundaryPanels[I].Visible:=not FPreviewOnly and
        (Y+FLinkedBoundaryPanels[I].Height>=-ViewHeight) and (Y<=ViewHeight*2);
    end;
    if (FViewportAfter<0) or (Length(Cards)<=EagerPreviewLimit) then
      for I:=0 to High(Cards) do UpdateCard(I)
    else begin
      for I:=FViewportFirst to FViewportAfter-1 do
        if (I<>ActiveBlock) and OutsideRange(I) then UpdateCard(I);
      if (FViewportEditor>=0) and (FViewportEditor<>ActiveBlock) and OutsideRange(FViewportEditor) and
         ((FViewportEditor<FViewportFirst) or (FViewportEditor>=FViewportAfter)) then UpdateCard(FViewportEditor);
      for I:=First to After-1 do UpdateCard(I);
      if (ActiveBlock>=0) and OutsideRange(ActiveBlock) then UpdateCard(ActiveBlock);
    end;
    FViewportFirst:=First; FViewportAfter:=After; FViewportEditor:=ActiveBlock;
    if Attached and (FSelectionStartBlock>=0) then UpdateDocumentSelection;
  finally Scroll.EnableAlign; end;
  if Freed then FMemoryTrimDue:=Min(FMemoryTrimDue,GetTickCount64+500);
  Result:=NeedDraft;
end;

procedure TMainForm.TrimPreviewCaches;
var NeedDraft:Boolean;
begin
  if (FPagedView<>nil) or FLayoutBusy or FDocumentDragging or (FViewportAfter<0) then Exit;
  Scroll.DisableAlign;
  try
    FLayoutBusy:=True;
    try NeedDraft:=UpdatePreviewViewport; finally FLayoutBusy:=False; end;
    if NeedDraft then begin UpdatePreviewCards(-1); LayoutPreview(nil,True); end;
  finally Scroll.EnableAlign; end;
end;

procedure TMainForm.SourceLayoutReady(Data:PtrInt);
begin
  { Keep the flag set through layout to avoid an idle retry loop when hidden. }
  try if Editor.Visible and not FLoading then LayoutCards(nil);
  finally FSourceLayoutQueued:=False; end;
end;

procedure TMainForm.WindowActivated(Sender:TObject);
begin
  if Assigned(FormulaEditor) and FormulaEditor.Showing then FormulaEditor.Invalidate;
end;

procedure TMainForm.WindowDeactivated(Sender:TObject);
begin
  FDocumentDragging:=False;
  if Assigned(FormulaEditor) then FormulaEditor.QueueFocusCompletion;
  if Assigned(PreambleEditor) then PreambleEditor.QueueFocusCompletion;
end;

procedure TMainForm.CardClick(Sender: TObject);
var Index,Offset:Integer; P:TPoint;
begin
  if FPagedView<>nil then Exit;
  if PluginSourceActive then begin if Editor.CanFocus then Editor.SetFocus; Exit; end;
  Index:=TControl(Sender).Tag; P:=Mouse.CursorPos;
  FinishInput;
  if (Index<0) or (Index>High(Cards)) then Exit;
  P:=PreviewImageAt(Index).ScreenToClient(P);
  Offset:=ParagraphHitOffset(Index,P);
  EquationMode:=True;
  if Index=ActiveBlock then
  begin
    if Editor.Visible then LoadEquation;
  end
  else EditBlock(Index);
  if FormulaBox.Visible then
  begin
    FormulaEditor.SetSourceCaret(Offset);
    if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
    RevealVisualCaret;
  end;
end;

procedure TMainForm.EditBlock(Index: Integer);
var SavedPosition,Anchor,EmptyIndex:Integer;
begin
  if PluginSourceActive then begin if Editor.CanFocus then Editor.SetFocus; Exit; end;
  if (Index<0) or (Index>High(Cards)) or (Index=ActiveBlock) then Exit;
  if ActiveBlock>=0 then FormulaEditor.FinishVisualSource;
  if ActiveBlock>=0 then FormulaEditor.FinishEmptyScript(True);
  FormulaEditor.FinishDefinitionEdit;
  SavedPosition:=Scroll.VertScrollBar.Position;
  if (ActiveBlock>=0) and (Document.Blocks.Count>1) and (Trim(Document.Blocks[ActiveBlock])='') then
  begin
    EmptyIndex:=ActiveBlock;
    { Remove the editing slot while preserving whitespace in the source. }
    if EmptyIndex>0 then Document.Blocks[EmptyIndex-1]:=Document.Blocks[EmptyIndex-1]+Document.Blocks[EmptyIndex]
    else Document.Blocks[1]:=Document.Blocks[0]+Document.Blocks[1];
    Document.Blocks.Delete(EmptyIndex);
    if Index>EmptyIndex then Dec(Index);
    BuildCards; SetPreviewScroll(Scroll,Scroll.HorzScrollBar.Position,SavedPosition);
  end;
  PreviewImageAt(Index);
  Anchor:=Cards[Index].DocumentTop;
  if ActiveBlock>=0 then
  begin
    Cards[ActiveBlock].Image.Visible:=True;
    if Cards[ActiveBlock].Draft<>nil then begin Cards[ActiveBlock].Draft.Visible:=True; Cards[ActiveBlock].Image.Visible:=False; end;
  end;
  Editor.Visible:=False;
  FormulaBox.Visible:=False;
  FLoading:=True;
  try
    ActiveBlock:=Index;
    if not EquationMode then begin
      Editor.Parent:=Cards[Index].Panel; Editor.Align:=alClient;
      LoadEditorText(Editor,Document.Blocks[Index],not FSwitchingDocument);
    end;
    Cards[Index].Image.Visible:=False;
    Editor.Visible:=not EquationMode;
  finally FLoading:=False; end;
  if EquationMode then LoadEquation else SourceSelectionChanged(Editor,[]);
  LayoutCards(nil);
  SetPreviewScroll(Scroll,Scroll.HorzScrollBar.Position,SavedPosition+Cards[Index].DocumentTop-Anchor);
  SavedPosition:=Scroll.VertScrollBar.Position;
  if not FSyncingFullSource then begin
    if Editor.Visible and Editor.CanFocus then Editor.SetFocus
    else if FormulaBox.Visible and FormulaEditor.CanFocus then FormulaEditor.SetFocus;
  end;
  SetPreviewScroll(Scroll,Scroll.HorzScrollBar.Position,SavedPosition);
end;

procedure TMainForm.SourceModeClick(Sender: TObject);
var Index,Anchor,Focus:Integer;
begin
  FinishInput;
  if FSplitView<>nil then begin FFullSource.SourceEditor.SetFocus; Exit; end;
  if CurrentVisualEditor<>nil then CurrentVisualEditor.FinishVisualSource;
  if (FPagedView<>nil) and not PluginSourceActive then begin
    FormulaEditor.SetParagraphSourceMode(True);
    if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
    UpdateStatusBar; Exit;
  end;
  if PluginSourceActive then begin ShowPluginSourceEditor; if Editor.CanFocus then Editor.SetFocus; Exit; end;
  if Document.PreambleOnly then begin EquationModeClick(nil); Exit; end;
  if Editor.Visible then begin if Editor.CanFocus then Editor.SetFocus; Exit; end;
  FormulaEditor.FinishDefinitionEdit;
  ReblockParagraph(0);
  Anchor:=0; Focus:=0;
  if (ActiveBlock>=0) and FormulaBox.Visible then FormulaEditor.GetSourceSelection(Anchor,Focus);
  ClearDocumentSelection;
  EquationMode := False; FPreambleEditing:=False;
  Index := ActiveBlock; if Index < 0 then Index := 0;
  ActiveBlock := -1; EditBlock(Index);
  if Editor.Visible and (ActiveBlock>=0) then SetEditorSelection(Editor,Document.Blocks[ActiveBlock],Anchor,Focus);
  Ribbon.ActivePageIndex := 0;
end;

procedure TMainForm.EquationModeClick(Sender: TObject);
var Anchor,Focus:Integer; WasSource,WasVisual:Boolean;
begin
  FinishInput;
  ExitSplitView;
  if (FPagedView<>nil) and not PluginSourceActive then begin
    FormulaEditor.SetParagraphSourceMode(False);
    if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
    UpdateStatusBar; Exit;
  end;
  if PluginSourceActive then begin ShowPluginSourceEditor; Exit; end;
  ReblockParagraph(0);
  WasSource:=Editor.Visible and (ActiveBlock>=0);
  WasVisual:=FormulaBox.Visible and (ActiveBlock>=0);
  if WasSource then ReadEditorSelection(Editor,Anchor,Focus);
  EquationMode := True; FPreviewOnly:=False; FPreambleEditing:=False;
  if Document.PreambleOnly then begin
    LayoutCards(nil); FPreambleEditing:=True;
    if PreambleEditor.CanFocus then PreambleEditor.SetFocus;
    Exit;
  end;
  if ActiveBlock < 0 then EditBlock(0) else if not FormulaBox.Visible then LoadEquation;
  if WasSource then FormulaEditor.SetSourceSelection(Anchor,Focus)
  else if not WasVisual then FormulaEditor.SelectFormula(0);
  if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
end;

procedure TMainForm.LoadEquation;
var SavedPosition:Integer;
begin
  if ActiveBlock<0 then Exit;
  FreeAndNil(FSourceParagraph);
  SavedPosition:=Scroll.VertScrollBar.Position;
  Editor.Visible:=False;
  FormulaBox.Parent:=Cards[ActiveBlock].Panel;
  FormulaBox.Visible:=True;
  FormulaEditor.SetContext(FEffectivePreamble,DocumentDirectory,Engine.Text,'',False);
  FormulaEditor.SetParagraphContext(Document,ActiveBlock,PreviewContext,FFoldedSources);
  if CompareParagraphs(Cards[ActiveBlock].SourceKey,Document.Blocks[ActiveBlock])=0 then begin
    FormulaEditor.LoadParagraph(Document.Blocks[ActiveBlock],nil,
      Cards[ActiveBlock].LayoutXML,Cards[ActiveBlock].LayoutPage,Cards[ActiveBlock].Positions);
    FormulaEditor.SetGeneratedPreview(Cards[ActiveBlock].Image,Cards[ActiveBlock].LayoutXML,Cards[ActiveBlock].LayoutPage);
  end else begin
    FormulaEditor.LoadParagraph(Document.Blocks[ActiveBlock],nil);
    FormulaEditor.SetGeneratedPreview(nil);
  end;
  Cards[ActiveBlock].Image.Visible:=False;
  if Cards[ActiveBlock].Draft<>nil then Cards[ActiveBlock].Draft.Visible:=False;
  FormulaEditor.PreviewFrame:=Cards[ActiveBlock].PreviewState;
  StatusText:='Visual editing';
  RefreshParagraphStyles(nil); LayoutCards(nil);
  SetPreviewScroll(Scroll,Scroll.HorzScrollBar.Position,SavedPosition);
end;

procedure TMainForm.VisualSelectionChanged(Sender:TObject);
var Anchor,Focus:Integer;
begin
  if FPagedView<>nil then begin
    if Sender=FPagedView.VisualEditor then PagedSelectionChanged(FPagedView);
    Exit;
  end;
  if FLoading then Exit;
  FormulaEditor.GetSourceSelection(Anchor,Focus);
  if FormulaEditor.VerticalNavigation and not FormulaEditor.SelectionGesture and
     (Anchor=Focus) and not FDocumentDragging then RevealVisualCaret;
  FPreambleEditing:=False; UpdateStatusBar;
  if FormulaEditor.FormulaSourceMode and not FormulaEditor.EditingSourcePreview then FormulaEditor.FormulaSourceMode:=False;
  if FormulaSourceButton<>nil then SetButtonDown(FormulaSourceButton,FormulaEditor.FormulaSourceMode);
  if FDocumentDragging or FormulaEditor.MouseSelecting then begin SyncFullSource; Exit; end;
  RefreshFontControls; UpdateParagraphControl(FormulaEditor.CurrentParagraphStyle);
  UpdateContextTabs(FormulaEditor.MathActive,FormulaEditor.EditingTable or
    (Pos('\begin{table',FormulaEditor.CurrentFloatSource)=1),
    FormulaEditor.EditingTheorem,
    not FDocumentDragging and not FormulaEditor.SelectionGesture,FormulaEditor.EditingFigure);
  SyncFullSource;
end;

procedure TMainForm.InsertEquationTemplate(Index:Integer);
var K:TMathKind;
begin
  FinishInput;
  if not BodyEditing then EquationModeClick(nil);
  if not BodyEditing then Exit;
  case Index of
    0: K:=mkIndexedRoot; 1: K:=mkMatrix; 2: K:=mkCases; 3: K:=mkAligned;
    4: K:=mkBinomial; 5: K:=mkAccent;
    else K:=mkRaw;
  end;
  if K<>mkRaw then FormulaEditor.InsertStructure(K)
  else case Index of
    6:FormulaEditor.InsertTeX('\sum_{n=1}^{\infty} a_n');
    7:FormulaEditor.InsertTeX('\int_a^b f(x)\,dx');
    else FormulaEditor.InsertTeX('\lim_{x\to 0} f(x)');
  end;
end;

procedure TMainForm.UpdateParagraph(const Value:string);
var Caret,Anchor:Integer; S:string;
begin
  if Editor.Visible then ReadEditorSelection(Editor,Anchor,Caret)
  else FormulaEditor.GetSourceSelection(Anchor,Caret);
  if not Document.EditParagraph(ActiveBlock,Value,Anchor,Caret) then Exit;
  S:=Document.Blocks[ActiveBlock];
  if S=Value then Exit;
  FLoading:=True;
  try
    if Editor.Visible then ReplaceEditorText(Editor,Value,S,Anchor,Caret)
    else begin
      FormulaEditor.ReplaceSource(S,Caret); FormulaEditor.SetSourceSelection(Anchor,Caret);
    end;
  finally FLoading:=False; end;
end;

procedure TMainForm.FormulaChanged(Sender: TObject);
begin
  if FPagedView<>nil then Exit;
  if FLoading or FRestoringHistory or (ActiveBlock<0) then Exit;
  if Document.Blocks[ActiveBlock]=FormulaEditor.Formula then Exit;
  if not FormulaEditor.WordEditPending then QueueReblock;
  ClearDocumentSelection;
  if not FormulaEditor.FormattingSource then RecordVisualEdit(FormulaEditor.EditCaretBefore);
  UpdateParagraph(FormulaEditor.Formula);
  UpdateParagraphControl(FormulaEditor.CurrentParagraphStyle);
  if (CommandsTab<>nil) and (CommandsTab.TabVisible or FormulaEditor.EditingDefinition) then
    UpdateContextTabs(FormulaEditor.MathActive,FormulaEditor.EditingTable,FormulaEditor.EditingTheorem,False);
  Modified:=True; UpdateTitle; QueuePreview(True);
end;

procedure TMainForm.InsertEquationClick(Sender: TObject);
begin
  FinishInput;
  if not FormulaBox.Visible then EquationModeClick(nil);
  if FormulaBox.Visible then
  begin
    FormulaEditor.InsertEquation('');
    if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
  end;
end;

procedure TMainForm.StructureClick(Sender: TObject);
begin
  FinishInput;
  if not BodyEditing then EquationModeClick(nil);
  if BodyEditing then FormulaEditor.InsertStructure(TMathKind(TComponent(Sender).Tag));
  if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
end;

procedure TMainForm.SymbolClick(Sender: TObject);
var Index:Integer;
begin
  FinishInput;
  if not BodyEditing then EquationModeClick(nil);
  Index:=TComponent(Sender).Tag;
  if BodyEditing and (Index>=Low(QuickSymbols)) and (Index<=High(QuickSymbols)) then
    FormulaEditor.InsertTeX(QuickSymbols[Index]);
  if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
end;

procedure TMainForm.FormatClick(Sender: TObject);
var Command,Value,AllText:string; A,B,PrefixLength,SavedScroll:Integer;
begin
  FinishInput;
  SavedScroll:=Scroll.VertScrollBar.Position;
  try
  Command:=MenuTextStyle(Sender);
  if Command='' then case TComponent(Sender).Tag of
    0:Command:='\textbf'; 1:Command:='\textit'; 2:Command:='\section';
    3:Command:='\subsection'; 4:Command:='\subsubsection';
    5:Command:='\section*'; 6:Command:='\subsection*'; 8:Command:=''; else Command:='\subsubsection*';
  end;
  if PluginSourceActive then begin
    FormatPluginSelection(Command);
    if Editor.CanFocus then Editor.SetFocus; Exit;
  end;
  if Editor.Visible then
  begin
    if (TComponent(Sender).Tag>=2) and (Command<>'') and (Editor.SelText<>'') then
      Editor.SelText:=Command+'{'+Editor.SelText+'}'
    else if TComponent(Sender).Tag>=2 then
    begin
      Value:=Trim(Editor.Lines[Editor.CaretY-1]);
      if (Pos('\section',Value)=1) or (Pos('\subsection',Value)=1) or (Pos('\subsubsection',Value)=1) then
        if (Pos('{',Value)>0) and (Value[Length(Value)]='}') then
          Value:=Copy(Value,Pos('{',Value)+1,Length(Value)-Pos('{',Value)-1);
      if Command='' then Editor.Lines[Editor.CaretY-1]:=Value
      else Editor.Lines[Editor.CaretY-1]:=Command+'{'+Value+'}';
    end
    else
    begin
      EditorSelectionRange(Editor,A,B);
      AllText:=Editor.Text; Value:=Editor.SelText; PrefixLength:=Length(Command)+1;
      if (A>=PrefixLength) and (Copy(AllText,A-PrefixLength+1,PrefixLength)=Command+'{') and (Copy(AllText,B+1,1)='}') then
      begin
        SetEditorSelection(Editor,AllText,A-PrefixLength,B+1);
        Editor.SelText:=Value; Dec(A,PrefixLength);
      end else begin
        if Value='' then Value:='Text'; Editor.SelText:=Command+'{'+Value+'}'; Inc(A,PrefixLength);
      end;
      SetEditorSelection(Editor,Editor.Text,A,A+Length(Value));
      SourceSelectionChanged(Editor,[]);
    end;
    Editor.SetFocus;
  end
  else
  begin
    if not BodyEditing then EquationModeClick(nil);
    if TComponent(Sender).Tag>=2 then FormulaEditor.SetHeading(Command)
    else FormulaEditor.FormatText(Command);
    if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
  end;
  finally SetPreviewScroll(Scroll,Scroll.HorzScrollBar.Position,SavedScroll); end;
end;

procedure TMainForm.SourceWrapClick(Sender:TObject);
var OldEditor,NewEditor:TSynEdit;
    Caret,SelBegin,SelEnd:TPoint; SavedTop:Integer; WasFocused,WasLoading:Boolean;
begin
  OldEditor:=Editor;
  Caret:=OldEditor.LogicalCaretXY; SelBegin:=OldEditor.BlockBegin; SelEnd:=OldEditor.BlockEnd;
  SavedTop:=OldEditor.TopLine; WasFocused:=OldEditor.Focused; WasLoading:=FLoading; FLoading:=True;
  if OldEditor=WrappedEditor then NewEditor:=PlainEditor else NewEditor:=WrappedEditor;
  try
    if NewEditor=nil then
    begin
      NewEditor:=TSynEdit.Create(Self); PlainEditor:=NewEditor;
      NewEditor.SetDefaultKeystrokes; NewEditor.ResetMouseActions;
      EnableSourceLinks(NewEditor);
    end;
    NewEditor.Visible:=False; NewEditor.Parent:=OldEditor.Parent;
    NewEditor.BoundsRect:=OldEditor.BoundsRect; NewEditor.Align:=OldEditor.Align;
    NewEditor.Font.PixelsPerInch:=OldEditor.Font.PixelsPerInch;
    NewEditor.Font.Assign(OldEditor.Font); UseNativeSourceFonts(NewEditor); NewEditor.Color:=OldEditor.Color;
    NewEditor.Options:=OldEditor.Options+[eoPersistentCaret]-[eoScrollPastEol];
    NewEditor.Options2:=OldEditor.Options2+[eoPersistentCaretStopBlink]-[eoScrollPastEolAddPage,eoScrollPastEolAutoCaret];
    NewEditor.Highlighter:=OldEditor.Highlighter; NewEditor.PopupMenu:=OldEditor.PopupMenu;
    { SynEdit gutter Assign shallow-copies its owned part list. Keep each
      editor's own parts; otherwise toggling wrap double-frees them on shutdown. }
    NewEditor.Gutter.Color:=OldEditor.Gutter.Color;
    NewEditor.Gutter.Visible:=OldEditor.Gutter.Visible;
    NewEditor.Gutter.Width:=OldEditor.Gutter.Width;
    NewEditor.TabWidth:=OldEditor.TabWidth;
    NewEditor.Keystrokes.Assign(OldEditor.Keystrokes); NewEditor.ReadOnly:=OldEditor.ReadOnly;
    LoadEditorText(NewEditor,OldEditor.Text);
    NewEditor.OnChange:=@EditorChanged; NewEditor.OnKeyDown:=@EditorKeyDown; NewEditor.OnMouseDown:=@SourceMouseDown;
    NewEditor.OnProcessCommand:=@SourceCommandBefore; NewEditor.OnCommandProcessed:=@SourceCommandAfter; NewEditor.OnStatusChange:=@SourceSelectionChanged;
    SetMenuChecked(SourceWrapMenuItem,NewEditor=WrappedEditor);
    SetButtonDown(SourceWrapButton,SourceWrapMenuItem.Checked);
    if SourceWrapMenuItem.Checked then NewEditor.ScrollBars:=ssVertical
    else NewEditor.ScrollBars:=ssBoth;
    NewEditor.LeftChar:=1; NewEditor.Visible:=OldEditor.Visible;
    Editor:=NewEditor;
    OldEditor.Visible:=False; OldEditor.Align:=alNone; OldEditor.Parent:=Self;
    Editor.LogicalCaretXY:=Caret; Editor.BlockBegin:=SelBegin; Editor.BlockEnd:=SelEnd; Editor.TopLine:=SavedTop;
    if SourceWrapMenuItem.Checked then Editor.LeftChar:=1;
    LayoutCards(nil);
    if WasFocused and Editor.CanFocus then Editor.SetFocus;
  finally FLoading:=WasLoading; end;
end;

procedure TMainForm.RecordVisualEdit(Caret:Integer);
var Index:Integer;
begin
  if FRestoringHistory then Exit;
  Index:=ActiveBlock;
  if FPagedView<>nil then Index:=FPagedView.EditingBlock;
  if FPreambleEditing then begin
    Index:=-2;
    if Caret<0 then Caret:=FPreambleFields.SourceOffset(PreambleEditor.SourceCaret);
  end else if Caret<0 then begin
    if Editor.Visible then Caret:=EditorPointOffset(Editor,Editor.LogicalCaretXY)
    else Caret:=FormulaEditor.SourceCaret;
  end;
  Document.History.Remember(Document,Index,Caret);
end;

function TMainForm.HistorySource:TSynEdit;
begin
  if FSplitView<>nil then Exit(FFullSource.SourceEditor);
  if Editor.Visible and not FPreambleEditing and (PluginSourceActive or Editor.CanUndo or Editor.CanRedo) then Exit(Editor);
  Result:=nil;
end;

procedure TMainForm.NavigateHistory(Undoing:Boolean; Steps:Integer);
var Index,Caret,I:Integer; Source:TSynEdit;
begin
  FinishInput;
  Source:=HistorySource;
  if Source<>nil then begin
    for I:=1 to Steps do if Undoing then Source.Undo else Source.Redo;
    UpdateHistoryControls; Exit;
  end;
  if FPagedView<>nil then begin
    FPagedView.RestoreHistory(Undoing,Steps);
    if Document.PreambleOnly then ContinuousViewClick(nil);
    UpdateHistoryControls; Exit;
  end;
  if FPreambleEditing then begin
    Index:=-2; Caret:=FPreambleFields.SourceOffset(PreambleEditor.SourceCaret);
  end else begin
    Index:=ActiveBlock;
    if Editor.Visible then Caret:=EditorPointOffset(Editor,Editor.LogicalCaretXY)
    else Caret:=FormulaEditor.SourceCaret;
  end;
  if not Document.History.Restore(Document,Undoing,Steps,Index,Caret) then Exit;
  FRestoringHistory:=True; FReblockQueued:=False; FPreambleRefreshDue:=0;
  try
    Inc(Revision); if Worker<>nil then Worker.Terminate;
    if not Document.PreambleOnly and (Document.Blocks.Count=0) then Document.Blocks.Add('');
    BuildCards;
    if Document.PreambleOnly or (Index=-2) then begin
      FPreviewOnly:=False; SetPreambleExpanded(True); LayoutCards(nil); FPreambleEditing:=True;
      PreambleEditor.SetSourceCaret(Max(0,FPreambleFields.DisplayOffset(Caret)));
      if PreambleEditor.CanFocus then PreambleEditor.SetFocus;
    end else begin
      EditBlock(EnsureRange(Index,0,Document.Blocks.Count-1));
      if Editor.Visible then SetEditorSelection(Editor,Editor.Text,Caret,Caret)
      else FormulaEditor.SetSourceCaret(Caret);
    end;
    Modified:=True; UpdateTitle; QueuePreview;
  finally FRestoringHistory:=False; end;
  UpdateHistoryControls;
end;

procedure TMainForm.UndoClick(Sender: TObject);
begin
  if (FSearch<>nil) and FSearch.EditingField then TCustomEdit(ActiveControl).Undo
  else NavigateHistory(True);
end;

procedure TMainForm.RedoClick(Sender: TObject);
begin
  if (FSearch=nil) or not FSearch.EditingField then NavigateHistory(False);
end;

procedure TMainForm.ClipboardClick(Sender:TObject);
var Handled:Boolean;
begin
  if ActiveControl is TCustomEdit then
  begin
    case TComponent(Sender).Tag of
      VK_X:TCustomEdit(ActiveControl).CutToClipboard;
      VK_C:TCustomEdit(ActiveControl).CopyToClipboard;
      VK_V:TCustomEdit(ActiveControl).PasteFromClipboard;
      VK_A:TCustomEdit(ActiveControl).SelectAll;
    end;
    Exit;
  end;
  if FSplitView<>nil then begin
    case TComponent(Sender).Tag of
      VK_X:FFullSource.SourceEditor.CutToClipboard;
      VK_C:FFullSource.SourceEditor.CopyToClipboard;
      VK_V:FFullSource.SourceEditor.PasteFromClipboard;
      VK_A:FFullSource.SourceEditor.SelectAll;
    end;
    Exit;
  end;
  if FPreambleEditing and (PreambleEditor<>nil) then begin
    PreambleEditor.ClipboardCommand(TComponent(Sender).Tag); Exit;
  end;
  if BodyEditing then
  begin
    Handled:=False; DocumentKey(Self,TComponent(Sender).Tag,[ssCtrl],Handled);
    if Handled then Exit;
  end;
  FinishInput;
  if Editor.Visible then
    case TComponent(Sender).Tag of
      VK_X:Editor.CommandProcessor(ecCut,'',nil);
      VK_C:Editor.CopyToClipboard;
      VK_V:Editor.CommandProcessor(ecPaste,'',nil);
      VK_A:Editor.SelectAll;
    end
  else if BodyEditing then FormulaEditor.ClipboardCommand(TComponent(Sender).Tag);
end;

procedure TMainForm.ExitClick(Sender:TObject);
begin Close; end;

function TMainForm.SelectorEntries(Kind:Integer; Entries:TStrings):Integer;
const Templates:array[0..8] of string=('Indexed root','Matrix (2 × 2)','Piecewise cases',
  'Aligned equations','Binomial','Accent','Sum with limits','Integral with limits','Limit');
var I:Integer; S:string;
begin
  Result:=-1;
  if (Kind in [0,1,3]) and not BodyEditing then Exit;
  case Kind of
    0:Result:=FormulaEditor.FormulaNames(Entries);
    1:begin FormulaEditor.FieldNames(Entries); Result:=FormulaEditor.ActiveField; end;
    2:for S in Templates do Entries.Add(S);
    3:FormulaEditor.MacroNames(Entries,True);
    4:begin
      for I:=0 to Engine.Items.Count-1 do Entries.Add(Engine.Items[I]);
      Result:=Engine.ItemIndex;
    end;
  end;
  if not (Kind in [0,1]) then Exit;
  for I:=0 to Entries.Count-1 do begin
    S:=Entries[I];
    if Length(S)>160 then S:=UTF8Copy(S,1,150)+'…';
    S:=StringReplace(S,#13,'',[rfReplaceAll]);
    S:=StringReplace(S,#10,' ',[rfReplaceAll]);
    Entries[I]:=StringReplace(S,#9,' ',[rfReplaceAll]);
  end;
end;

procedure TMainForm.PopulateSelectorMenu(Sender:TObject);
var MenuGroup,Item:TMenuItem; Entries:TStringList; I,Current,First,Kind:Integer;
begin
  MenuGroup:=TMenuItem(Sender); Kind:=MenuGroup.Tag; Entries:=TStringList.Create;
  try
    Current:=SelectorEntries(Kind,Entries); MenuGroup.Clear;
    if Entries.Count=0 then begin
      Item:=TMenuItem.Create(MenuGroup); Item.Caption:='(No items available)';
      Item.Enabled:=False; MenuGroup.Add(Item); Exit;
    end;
    First:=EnsureRange(Current-MenuEntryLimit div 2,0,Max(0,Entries.Count-MenuEntryLimit));
    for I:=First to Min(Entries.Count,First+MenuEntryLimit)-1 do begin
      Item:=TMenuItem.Create(MenuGroup);
      Item.Caption:=StringReplace(UTF8Copy(Entries[I],1,64),'&','&&',[rfReplaceAll]);
      if UTF8Length(Entries[I])>64 then Item.Caption:=Item.Caption+'…';
      if Kind=3 then Item.Hint:=Entries[I];
      Item.Tag:=I; Item.OnClick:=@SelectorMenuClick;
      if Kind in [0,1,4] then begin Item.RadioItem:=True; SetMenuChecked(Item,I=Current); end;
      MenuGroup.Add(Item);
    end;
    if Entries.Count>MenuEntryLimit then begin
      Item:=TMenuItem.Create(MenuGroup); Item.Caption:='-'; MenuGroup.Add(Item);
      Item:=TMenuItem.Create(MenuGroup); Item.Caption:=Format('Search all %d…',[Entries.Count]);
      Item.Tag:=-1; Item.OnClick:=@SelectorMenuClick; MenuGroup.Add(Item);
    end;
  finally Entries.Free; end;
end;

function TMainForm.SearchEntry(const Title:string; Entries:TStrings; Current:Integer):Integer;
var Picker:TCommandSearchForm;
begin
  Picker:=TCommandSearchForm.Create(Self);
  try Result:=Picker.Choose(Title,Entries,Current);
  finally Picker.Free; end;
end;

procedure TMainForm.SelectorMenuClick(Sender:TObject);
var Item:TMenuItem; Kind,Index,Current:Integer; Value:string;
    Entries:TStringList;
begin
  if FLoading then Exit;
  Item:=TMenuItem(Sender); Kind:=Item.Parent.Tag; Index:=Item.Tag; Value:=Item.Hint;
  if (Kind in [0,1,3]) and not BodyEditing then Exit;
  if Index<0 then begin
    Entries:=TStringList.Create;
    try
      Current:=SelectorEntries(Kind,Entries);
      Index:=SearchEntry(StringReplace(Item.Parent.Caption,'&','',[rfReplaceAll]),Entries,Current);
      if Index<0 then Exit;
      Value:=Entries[Index];
    finally Entries.Free; end;
  end;
  case Kind of
    0:FormulaEditor.SelectFormula(Index);
    1:FormulaEditor.SelectField(Index);
    2:InsertEquationTemplate(Index);
    3:begin FinishInput; FormulaEditor.InsertCommand(Value); end;
    4:begin
      if Index<Engine.Items.Count then begin Engine.ItemIndex:=Index; EngineChanged(Engine); end;
      Exit;
    end;
  end;
  if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
end;


function EndsParagraph(const S:string):Boolean;
var P:Integer;
begin
  P:=Length(S);
  while (P>0) and (S[P] in [' ',#9,#13]) do Dec(P);
  if (P=0) or (S[P]<>#10) then Exit(False);
  Dec(P); while (P>0) and (S[P] in [' ',#9,#13]) do Dec(P);
  Result:=(P>0) and (S[P]=#10);
end;

procedure TMainForm.EditorChanged(Sender: TObject);
begin
  if PluginSourceActive and not FLoading then begin
    FPluginSourceDue:=GetTickCount64+150; Modified:=True; UpdateTitle; Exit;
  end;
  if FLoading or FRestoringHistory or (ActiveBlock < 0) then Exit;
  Document.History.Clear;
  QueueReblock;
  UpdateParagraph(Editor.Text);
  Modified:=True; UpdateTitle; QueuePreview(True);
end;

procedure TMainForm.SourceCommandBefore(Sender:TObject; var Command:TSynEditorCommand; var AChar:TUTF8Char; Data:Pointer);
begin
  if PluginSourceActive then begin FSourceUndoBlock:=False; Exit; end;
  FSourceUndoBlock:=(Command>=ecEditCommandFirst) and (Command<=ecEditCommandLast) and
    (Command<>ecUndo) and (Command<>ecRedo);
  if FSourceUndoBlock then begin FSourceBeforeCommand:=Editor.Text; Editor.BeginUndoBlock; end;
end;

procedure TMainForm.SourceCommandAfter(Sender:TObject; var Command:TSynEditorCommand; var AChar:TUTF8Char; Data:Pointer);
var Spans:TMathSpans; I,Removed:Integer; NewSource:string; P:TPoint;
begin
  try
    if not FSourceUndoBlock then Exit;
    NewSource:=Editor.Text; Removed:=Length(FSourceBeforeCommand)-Length(NewSource);
    if (Removed<=0) or (Pos('$$',NewSource)=0) then Exit;
    Spans:=FindMath(FSourceBeforeCommand);
    for I:=0 to High(Spans) do
      if not Spans[I].DisplayMath and (Spans[I].Environment='') and
         (Spans[I].Start>1) and (FSourceBeforeCommand[Spans[I].Start-1]='$') and
         (Spans[I].Count=Removed) and
         (NewSource=Copy(FSourceBeforeCommand,1,Spans[I].Start-1)+
           Copy(FSourceBeforeCommand,Spans[I].Start+Spans[I].Count,MaxInt)) then
      begin
        P:=SourceBytePoint(NewSource,Spans[I].Start-1);
        Editor.TextBetweenPoints[P,P]:=' ';
        Editor.LogicalCaretXY:=P;
        Break;
      end;
  finally
    if FSourceUndoBlock then begin FSourceBeforeCommand:=''; FSourceUndoBlock:=False; Editor.EndUndoBlock; end;
  end;
end;

procedure TMainForm.QueueReblock;
begin
  if FReblockQueued and (FReblockIndex=ActiveBlock) then Exit;
  FReblockIndex:=ActiveBlock;
  FReblockHadBreak:=Editor.Visible and EndsParagraph(Document.Blocks[ActiveBlock]);
  FReblockQueued:=True;
  Application.QueueAsyncCall(@ReblockParagraph,0);
end;

procedure TMainForm.ReblockParagraph(Data:PtrInt);
var Parts:TTeXDocument; I,Index,Offset,Target,Local,SavedScroll:Integer;
    Content:string; SourceMode,HasBreak,JoinNext:Boolean;
begin
  if not FReblockQueued then Exit;
  FReblockQueued:=False; Index:=ActiveBlock;
  if FLoading or FRestoringHistory or (Index<0) or (Index<>FReblockIndex) or
     (Index>=Document.Blocks.Count) or (not Editor.Visible and not FormulaBox.Visible) then Exit;
  SourceMode:=Editor.Visible; Content:=Document.Blocks[Index];
  HasBreak:=SourceMode and EndsParagraph(Content);
  JoinNext:=SourceMode and FReblockHadBreak and not HasBreak and (Index<Document.Blocks.Count-1);
  if JoinNext then Content:=Content+Document.Blocks[Index+1];
  Parts:=TTeXDocument.Create;
  try
    Parts.Parse(Content);
    if (Parts.Preamble<>'') or (Parts.Ending<>'') then Exit;
    if HasBreak and not FReblockHadBreak and (Trim(Content)<>'') then Parts.Blocks.Add('');
    if not JoinNext and (Parts.Blocks.Count<2) then Exit;
    if SourceMode then Offset:=EditorCaretOffset(Editor)
    else Offset:=FormulaEditor.SourceCaret;
    Parts.LocateOffset(Offset,Target,Local);
    SavedScroll:=Scroll.VertScrollBar.Position;
    if JoinNext then Document.Blocks.Delete(Index+1);
    Document.Blocks[Index]:=Parts.Blocks[0];
    for I:=1 to Parts.Blocks.Count-1 do Document.Blocks.Insert(Index+I,Parts.Blocks[I]);
    BuildCards; EditBlock(Index+Target);
    if SourceMode then Editor.LogicalCaretXY:=SourceBytePoint(Document.Blocks[ActiveBlock],Local)
    else begin
      FormulaEditor.SetSourceCaret(Local);
      SetPreviewScroll(Scroll,Scroll.HorzScrollBar.Position,SavedScroll);
    end;
    QueuePreview;
  finally Parts.Free; end;
end;

procedure TMainForm.ParagraphBreak(Sender:TObject);
var Before,After:string; Index:Integer; Parts:TTeXDocument;
begin
  if ActiveBlock<0 then Exit;
  if not FormulaEditor.SplitParagraph(Before,After) then Exit;
  if Trim(Document.Blocks[ActiveBlock])='' then
  begin
    FormulaEditor.ReplaceSource(Document.Blocks[ActiveBlock]+LineEnding,Length(Document.Blocks[ActiveBlock])+Length(LineEnding));
    Exit;
  end;
  Parts:=TTeXDocument.Create;
  try
    Parts.Parse(Before+LineEnding+LineEnding+After);
    if (Parts.Blocks.Count<2) and (Trim(Before)<>'') and (Trim(After)<>'') then
    begin
      FormulaEditor.ReplaceSource(Before+LineEnding+LineEnding+After,Length(Before)+2*Length(LineEnding));
      Exit;
    end;
  finally Parts.Free; end;
  RecordVisualEdit;
  Index:=ActiveBlock;
  Document.Blocks[Index]:=TrimRight(Before)+LineEnding+LineEnding;
  After:=TrimLeft(After);
  if Index<Document.Blocks.Count-1 then After:=TrimRight(After)+LineEnding+LineEnding;
  Document.Blocks.Insert(Index+1,After);
  Modified:=True; BuildCards;
  if Trim(Before)='' then EditBlock(Index) else EditBlock(Index+1);
  FormulaEditor.SetSourceCaret(0);
  UpdateTitle; QueuePreview;
end;

procedure TMainForm.ParagraphBoundary(Sender:TObject; Direction:Integer; Merge:Boolean);
var Target,Index,Offset:Integer; Before,After:string; P:TPoint; Vertical:Boolean;
begin
  Target:=ActiveBlock+Direction;
  if (Target<0) or (Target>=Document.Blocks.Count) then Exit;
  if not Merge then
  begin
    Vertical:=FormulaEditor.VerticalNavigation; P:=FormulaEditor.CaretPoint;
    EditBlock(Target);
    if Vertical then begin
      if Direction<0 then P.Y:=FormulaEditor.PreferredHeight-1 else P.Y:=0;
      FormulaEditor.HitOffset(P.X,P.Y); Exit;
    end;
    if Direction<0 then FormulaEditor.SetSourceCaret(Length(TrimRight(Document.Blocks[ActiveBlock])))
    else FormulaEditor.SetSourceCaret(0);
    Exit;
  end;
  RecordVisualEdit;
  Index:=Min(ActiveBlock,Target);
  Before:=TrimRight(Document.Blocks[Index]); After:=TrimLeft(Document.Blocks[Index+1]);
  Offset:=Length(Before);
  Document.Blocks[Index]:=Before+After; Document.Blocks.Delete(Index+1);
  if Index<Document.Blocks.Count-1 then
    Document.Blocks[Index]:=TrimRight(Document.Blocks[Index])+LineEnding+LineEnding;
  Modified:=True; BuildCards; EditBlock(Index); FormulaEditor.SetSourceCaret(Offset);
  UpdateTitle; QueuePreview;
end;

procedure TMainForm.EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    Key := 0;
    PreviewClick(nil);
  end;
end;

procedure TMainForm.CheckPreviewTools;
begin
  FCompilerAvailable:=CompilerAvailable(Engine.Text,DocumentDirectory) and (VectorPDFSupported or (FindTool('pdftoppm')<>''));
end;
function TMainForm.UseCompiledPreview:Boolean;
begin
  Result:=(FRealtimeCompile or FManualPreview) and FCompilerAvailable and not PluginSourceActive and
    not Document.PreambleOnly and CompilableTeXDocument(FEffectivePreamble) and not BeamerSettings(FEffectivePreamble).Enabled;
end;
procedure TMainForm.QueuePreview(LocalEdit:Boolean; CompileNow:Boolean);
var NewPreamble:string; Anchor,Focus,LeftGutter:Integer;
begin
  if not SyncLinkedSource then Exit;
  FManualPreview:=CompileNow;
  if FSplitView<>nil then begin
    FDocumentRefreshDue:=0; Pending:=False;
    if FFullSource.SourceText<>Document.Source then begin
      FFullSource.Selection(Anchor,Focus); FFullSource.LoadSource(Document.Source,Anchor,Focus);
    end;
    FSplitView.Changed; Exit;
  end;
  if PluginSourceActive then begin
    Pending:=False; FPermanentAvailable:=False; FDocumentRefreshDue:=0;
    if Worker<>nil then Worker.Terminate;
    RefreshProjectContext; UpdatePreviewCards(1); LayoutCards(nil); Exit;
  end;
  if LocalEdit and (FPagedView=nil) then begin
    FPermanentAvailable:=UseCompiledPreview;
    Inc(Revision); Pending:=FPermanentAvailable; Due:=GetTickCount64+1200;
    FDocumentRefreshDue:=GetTickCount64+120;
    if Worker<>nil then Worker.Terminate;
    if ActiveBlock>=0 then begin
      Cards[ActiveBlock].PreviewState:=Ord(FPermanentAvailable);
      if FormulaBox.Visible then FormulaEditor.PreviewFrame:=Cards[ActiveBlock].PreviewState;
    end;
    { An ordinary keystroke rarely changes the card bounds. Keep the other
      paragraphs and the scroll range intact while the editor still fits. }
    LeftGutter:=FormulaEditor.MarginLeft;
    if (ActiveBlock<0) or not FormulaBox.Visible or
       (FormulaEditor.PreferredHeight<>FormulaBox.Height) or
       (FormulaEditor.PreferredWidth<>FormulaBox.Width) or (LeftGutter<>FormulaEditor.MarginLeft) then
      LayoutCards(nil);
    SyncFullSource; Exit;
  end;
  FDocumentRefreshDue:=0;
  NewPreamble:=SyncDocumentPackages;
  if NewPreamble<>Document.Preamble then begin
    Document.Preamble:=NewPreamble;
    if FPagedView<>nil then Inc(Revision)
    else FormulaEditor.SetContext(Document.Preamble,DocumentDirectory,Engine.Text,'',False);
  end;
  if FPagedView<>nil then begin
    if FContextPreamble<>Document.Preamble then RefreshProjectContext;
    if FPagedView.UpdatePreamble(Document.Preamble,Engine.Text,FProjectHeader,FProjectAfter) then RefreshParagraphStyles(nil);
    Exit;
  end;
  Inc(Revision);
  Pending := True;
  RefreshProjectContext; FPermanentAvailable:=UseCompiledPreview;
  if not FPermanentAvailable then Pending:=False;
  Due := GetTickCount64 + 1200;
  if Assigned(Worker) then Worker.Terminate;
  NotifyProjectChanged; RefreshPreambleEditor; UpdateSourceFonts; UpdatePreviewCards(1); LayoutCards(nil);
  if FPermanentAvailable then StatusText := 'Preview pending'
  else if BeamerSettings(FEffectivePreamble).Enabled then StatusText:='Presentation · all overlays'
  else if Document.PreambleOnly then StatusText:='Preamble source'
  else if not FRealtimeCompile or not FCompilerAvailable then StatusText:='Native instant preview'
  else StatusText:='Source fragment · instant preview';
  SyncFullSource;
end;

procedure TMainForm.FinishInput;
var Visual:TMathEditor;
begin
  Visual:=CurrentVisualEditor;
  if Visual<>nil then Visual.FinishCommand(False);
end;

procedure TMainForm.RefreshMeasuredPreviews(Diagrams:Boolean);
var Anchor:TPreviewAnchor; I:Integer;
  procedure RefreshDraft(Target:TMathEditor);
  begin
    if Target=nil then Exit;
    if Diagrams then begin
      if not Target.HasDiagramPreview then Exit;
    end else if not (HasPageReferences(Target.Formula) or IsGeneratedTeXBlock(Target.Formula)) then Exit;
    Target.RefreshPreview;
  end;
begin
  Anchor:=CapturePreviewAnchor;
  if FormulaBox.Visible then RefreshDraft(FormulaEditor);
  for I:=0 to High(Cards) do RefreshDraft(Cards[I].Draft);
  LayoutPreview(@Anchor);
end;

procedure TMainForm.EditorIdle(Sender:TObject; var Done:Boolean);
var Context:TTeXContext;
begin
  ReleaseDeferredWidgets;
  if FLoading or FTickBusy or FLayoutBusy or FDocumentDragging or (FDocumentRefreshDue<>0) or
     (FPagedView<>nil) or (FSplitView<>nil) then Exit;
  Context:=PreviewContext;
  if (Context=nil) or (Context.NativePageJob=nil) or FormulaEditor.MouseSelecting then Exit;
  if GetTickCount64<FMeasurePagesAfter then Exit;
  if AdvanceNativePages(Context,GetTickCount64+8) then RefreshMeasuredPreviews(False)
  else Done:=False;
end;

procedure TMainForm.Tick(Sender: TObject);
var Viewport:TScrollBox; ScrollPosition:TPoint;
  procedure RefreshPictures(ParentControl:TWinControl);
  var I:Integer; Child:TControl;
  begin
    for I:=0 to ParentControl.ControlCount-1 do begin
      Child:=ParentControl.Controls[I];
      if not Child.Visible then Continue;
      if Child is TMathEditor then Child.Invalidate
      else if Child is TWinControl then begin
        if Child is TNativePage then Child.Invalidate;
        RefreshPictures(TWinControl(Child));
      end;
    end;
  end;
begin
  if FTickBusy or (csDestroying in ComponentState) then Exit;
  FTickBusy:=True;
  try
  FPreviewLayoutDeadline:=GetTickCount64+12;
  if (FPluginSourceDue<>0) and (GetTickCount64>=FPluginSourceDue) then RefreshPluginSource;
  if RefreshSystemAppearance then ApplyAppearance;
  if (FDocumentRefreshDue<>0) and (GetTickCount64>=FDocumentRefreshDue) then begin
    if (FPagedView<>nil) and Document.PreambleOnly and not PluginSourceActive then ContinuousViewClick(nil)
    else QueuePreview;
  end;
  TrimTeXGlyphs; CompletePDF; UpdateStatusBar;
  if FOutlines<>nil then FOutlines.CollectReady;
  if FPagedView<>nil then Viewport:=FPagedView.ScrollBox else Viewport:=Scroll;
  if FinishFigureReads then RefreshPictures(Viewport);
  ScrollPosition:=Point(Viewport.HorzScrollBar.Position,Viewport.VertScrollBar.Position);
  if ScrollPosition<>FLastPreviewScroll then FMeasurePagesAfter:=GetTickCount64+90;
  MaintainTeXFileSearch((FSplitView=nil) and (ScrollPosition<>FLastPreviewScroll));
  FLastPreviewScroll:=ScrollPosition;
  if (FNavigationRevision<>Revision) and FNavigation.Visible and
    ((FSplitView=nil) or not FSplitView.Busy) then begin RefreshNavigation; FNavigationRevision:=Revision; end;
  if FSplitView<>nil then Exit;
  TrimPreviewCaches;
  if (GetTickCount64>=FMemoryTrimDue) and not FDocumentDragging then begin
    ReleaseUnusedNativeMemory; FMemoryTrimDue:=GetTickCount64+5000;
  end;
  if (FPreambleRefreshDue<>0) and (GetTickCount64>=FPreambleRefreshDue) then begin
    FPreambleRefreshDue:=0; RefreshProjectContext; NotifyProjectChanged; RefreshPreambleEditor; UpdateSourceFonts;
    UpdatePreviewCards(1); LayoutCards(nil);
  end;
  PumpDiagramPreviews;
  if (FDiagramRevision<>DiagramPreviewRevision) and not FDocumentDragging and not FormulaEditor.MouseSelecting then begin
    FDiagramRevision:=DiagramPreviewRevision; RefreshMeasuredPreviews(True);
  end;
  if Assigned(Worker) and Worker.Finished and not FDocumentDragging and not FormulaEditor.MouseSelecting then
    CompleteParagraphPreview;
  if Pending and FPermanentAvailable and (Worker = nil) and (GetTickCount64 >= Due) then
  begin
    Pending := False;
    Worker:=ParagraphPreviewJob;
    Worker.PageLayoutOnly:=VectorPDFSupported and not FPreviewRasterFallback;
    StatusText := 'Rendering with ' + Engine.Text + '…';
    Worker.Start;
  end;
  finally FPreviewLayoutDeadline:=0; FTickBusy:=False; end;
end;

function TMainForm.MayDiscard: Boolean;
var Prompt:TForm; DisplayName:string; Answer:Integer;
begin
  Result := True;
  if not Modified then Exit;
  DisplayName:=ExtractFileName(FileName); if DisplayName='' then DisplayName:='Untitled.tex';
  Prompt:=CreateMessageDialog('Unsaved changes','Save changes to "'+DisplayName+'" before continuing?',
    mtConfirmation,[mbYes,mbNo,mbCancel]);
  try
    Prompt.Position:=poMainFormCenter; ApplyTheme(Prompt); Answer:=Prompt.ShowModal;
  finally Prompt.Free; end;
  case Answer of
    mrYes: Result := SaveDocument(False);
    mrNo: Result := True;
    else Result := False;
  end;
end;

procedure TMainForm.NewClick(Sender: TObject);
var Session:TOpenDocument;
begin
  FinishInput;
  Session:=TOpenDocument.Create; Session.Document:=TTeXDocument.Create; Session.Document.Parse(Starter);
  Session.EngineIndex:=Engine.ItemIndex;
  Session.Parking:=TPanel.Create(Self); Session.Parking.Parent:=Self; Session.Parking.Visible:=False;
  FSessions.Add(Session); FileTabs.Tabs.Add('Untitled.tex'); SwitchDocument(FSessions.Count-1);
end;

procedure TMainForm.LoadDocument(const Path: string; Reload:Boolean);
var Value,FullPath:string; EngineIndex,I:Integer;
    Session:TOpenDocument; ProjectFiles:TTeXProject; Reuse,WasPaged,WasSplit:Boolean;
  procedure ReadEngine(const Source:string);
  var Index:Integer;
  begin
    Index:=Engine.Items.IndexOf(LowerCase(TeXDirective(Source,'program')));
    if Index>=0 then EngineIndex:=Index;
  end;
begin
  FManualPreview:=False;
  Value:=FindExtensionFormat(Path);
  if (Value<>'') or ((ExtractFileExt(Path)<>'') and
    (Pos('|'+LowerCase(ExtractFileExt(Path))+'|','|.tex|.ltx|.sty|.cls|')=0)) then begin OpenPluginSource(Path,Value); Exit; end;
  FPreambleRefreshDue:=0;
  FullPath:=ExpandFileName(Path);
  Reuse:=False;
  for I:=0 to OpenFileCount-1 do if OpenFileName(I)=FullPath then begin SwitchDocument(I); if not Reload then Exit; Reuse:=True; Break; end;
  Session:=nil;
  try
    try
      Value:=ReadTeXSourceFile(FullPath,0,fmShareDenyWrite);
      Session:=TOpenDocument.Create; Session.Document:=TTeXDocument.Create;
      Session.Document.ParseFile(Value); Session.DiskKey:=SourceFingerprint(Value); Session.FileName:=FullPath; EngineIndex:=Engine.ItemIndex;
      Session.Parking:=TPanel.Create(Self); Session.Parking.Parent:=Self; Session.Parking.Visible:=False;
      Session.RootName:=TTeXProject.RootFile(Value,FullPath);
      ProjectFiles:=nil;
      try
        if (Session.RootName<>'') and (Session.RootName<>FullPath) then begin
          ProjectFiles:=Project;
          for I:=0 to FSessions.Count-1 do if (I<>FSessionIndex) and (OpenFileName(I)=Session.RootName) then
            EngineIndex:=TOpenDocument(FSessions[I]).EngineIndex;
          ReadEngine(ProjectFiles.ReadSource(Session.RootName));
        end;
        ReadEngine(Session.Document.Preamble);
        if not Session.Document.PreambleOnly and HasBodyInputs(Value,Session.Document.Preamble) then begin
          if ProjectFiles=nil then ProjectFiles:=Project;
          ProjectFiles.Engine:=Engine.Items[EngineIndex];
          Session.Linked:=TLinkedSource.Create; Session.Linked.Load(Value,FullPath,ProjectFiles,True);
          if Session.Linked.Text<>Value then Session.Document.ParseFile(Session.Linked.Text);
        end;
      finally ProjectFiles.Free; end;
      Session.EngineIndex:=EngineIndex;
      Session.PageMode:=(FPagedView<>nil) and not Session.Document.PreambleOnly;
      if Reuse or ((FSessions.Count=1) and (FileName='') and not Modified and not PluginSourceActive) then begin
        WasSplit:=FSplitView<>nil; ExitSplitView;
        WasPaged:=FPagedView<>nil;
        if WasPaged then begin FPagedView.VisualEditor.FinishCommand; FreeAndNil(FPagedView); end;
        TOpenDocument(FSessions[FSessionIndex]).PageMode:=False; Scroll.Visible:=True;
        FormulaEditor.InvalidateContext; FSelectionContext.Invalidate;
        FreeAndNil(TOpenDocument(FSessions[FSessionIndex]).Linked);
        TOpenDocument(FSessions[FSessionIndex]).Linked:=Session.Linked; Session.Linked:=nil;
        TOpenDocument(FSessions[FSessionIndex]).DiskKey:=Session.DiskKey;
        Document.Assign(Session.Document); FileName:=FullPath; Engine.ItemIndex:=EngineIndex; CheckPreviewTools; EquationMode:=True; FPreambleExpanded:=False;
        Document.History.Clear;
        TOpenDocument(FSessions[FSessionIndex]).RootName:=Session.RootName; FreeAndNil(Session);
        Modified:=False; RefreshProjectContext; BuildCards; UpdateTitle; QueuePreview;
        if WasSplit then SplitViewClick(nil)
        else if WasPaged and not Document.PreambleOnly then PagedViewClick(nil);
      end else begin
        FSessions.Add(Session); Session:=nil;
        FileTabs.Tabs.Add(ExtractFileName(FullPath)); SwitchDocument(FSessions.Count-1);
      end;
    finally Session.Free; end;
    except
      on E: Exception do MessageDlg('Cannot open file', E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TMainForm.OpenClick(Sender: TObject);
var D: TOpenDialog; Path:string;
begin
  FinishInput;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'LaTeX files|*.tex;*.ltx;*.sty;*.cls|'+ExtensionSourceFilter('')+'All files|*';
    D.Options:=D.Options+[ofAllowMultiSelect];
    if D.Execute then for Path in D.Files do LoadDocument(Path);
  finally
    D.Free;
  end;
end;

procedure TMainForm.CheckWriteTarget(const Path:string; ExceptTab:Integer);
var I:Integer; Key,OpenPath:string; Links:TLinkedSource;
begin
  Key:=DocumentFileID(Path);
  for I:=0 to OpenFileCount-1 do begin
    if I=ExceptTab then Continue;
    OpenPath:=OpenFileName(I); Links:=TOpenDocument(FSessions[I]).Linked;
    if ((OpenPath<>'') and (DocumentFileID(OpenPath)=Key)) or
       ((Links<>nil) and (Links.IncludedFileWithID(Key)<>'')) then
      raise Exception.Create('This file is open in PasTeX. Choose a different name.');
  end;
end;

function TMainForm.SaveDocument(ChooseName: Boolean): Boolean;
var D:TSaveDialog; Path,Value:string; Renamed:Boolean; Session:TOpenDocument;
begin
  Result := False;
  if FPluginSourceDue<>0 then RefreshPluginSource;
  if FSplitView=nil then begin CurrentVisualEditor.FinishDefinitionEdit; CurrentVisualEditor.FinishVisualSource; end;
  if FDocumentRefreshDue<>0 then QueuePreview;
  Path := FileName;
  if ChooseName or (Path = '') then
  begin
    D := TSaveDialog.Create(Self);
    try
      if PluginSourceActive then begin
        D.Filter:=TOpenDocument(FSessions[FSessionIndex]).FormatName+'|*.'+TOpenDocument(FSessions[FSessionIndex]).SourceExtension;
        D.DefaultExt:=TOpenDocument(FSessions[FSessionIndex]).SourceExtension;
      end
      else begin D.Filter := 'LaTeX files|*.tex'; D.DefaultExt := 'tex'; end;
      D.FileName := Path;
      D.Options := D.Options + [ofOverwritePrompt];
      if not D.Execute then Exit;
      Path := ExpandFileName(D.FileName);
    finally
      D.Free;
    end;
  end;
  Session:=TOpenDocument(FSessions[FSessionIndex]); Renamed:=not SameFileName(FileName,Path);
  try
    if Renamed then CheckWriteTarget(Path,FSessionIndex);
    if LinkedProject<>nil then begin
      if not SyncLinkedSource then Exit;
      SaveLinkedProject(Path); Value:=LinkedProject.FileSource(Path);
    end else begin
      if PluginSourceActive then Value:=Editor.Text else Value:=Document.Source;
      if not ChooseName and not Renamed and not MatchesSavedFile(Path,Session.DiskKey,Value) then
        case QuestionDlg('File changed on disk',ExtractFileName(Path)+' changed outside PasTeX. Save your edits as a separate file?',
          mtWarning,[mrYes,'Save As…',mrNo,'Replace file',mrCancel,'Cancel','IsDefault'],0) of
          mrYes:Exit(SaveDocument(True));
          mrNo:;
          else Exit;
        end;
      SaveTextFile(Path,Value);
    end;
    Session.DiskKey:=SourceFingerprint(Value); FileName:=Path; Modified:=False; UpdateTitle;
    if FSplitView=nil then QueuePreview
    else if Renamed then FSplitView.LoadDocument(FileName,DocumentDirectory,Engine.Text);
    Result:=True;
  except
    on E: Exception do
    begin
      MessageDlg('Cannot save file', E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TMainForm.SaveClick(Sender: TObject);
begin
  FinishInput;
  SaveDocument(False);
end;

procedure TMainForm.SaveAsClick(Sender: TObject);
begin
  FinishInput;
  SaveDocument(True);
end;

procedure TMainForm.PreviewClick(Sender: TObject);
var Manual:Boolean;
begin
  FinishInput;
  if FSplitView<>nil then begin FSplitView.Changed; Exit; end;
  if PluginSourceActive then begin RefreshPluginSource; Exit; end;
  Manual:=(Sender<>nil) and (Sender<>FormulaEditor);
  if Manual then InvalidateProjectContext;
  if FPagedView<>nil then begin FPagedView.Recompile(Engine.Text); Exit; end;
  FormulaEditor.FinishDefinitionEdit;
  EquationMode:=True; FPreviewOnly:=not Document.PreambleOnly; FPreambleEditing:=Document.PreambleOnly;
  Document.ParseFile(Document.Source);
  BuildCards;
  QueuePreview(False,Manual);
  Due := 0;
end;

procedure TMainForm.AddClick(Sender: TObject);
var N: Integer;
begin
  FinishInput;
  if Document.PreambleOnly then begin EquationModeClick(nil); Exit; end;
  EquationMode:=True;
  N := Document.Blocks.Count - 1;
  if Trim(Document.Blocks[N]) <> '' then
  begin
    Document.Blocks[N] := TrimRight(Document.Blocks[N]) + LineEnding + LineEnding;
    Document.Blocks.Add(LineEnding);
  end;
  Modified := True;
  BuildCards;
  UpdateTitle;
  QueuePreview;
  EditBlock(Document.Blocks.Count - 1);
end;

procedure TMainForm.PreambleClick(Sender: TObject);
var D:TPreambleForm; P:string; Applied:Boolean;
begin
  FinishInput;
  D := TPreambleForm.Create(Self); Applied:=False;
  try
    P := Document.Preamble;
    D.Load(P,DocumentDirectory);
    D.ConfigureSource(FSourceFontPreference,Editor.Font.Size,SourceWrapMenuItem.Checked);
    if D.ShowModal = mrOK then
    begin
      P:=D.Source;
      if HasTeXDocumentClass(P) and (TeXHeaderLength(P)=0) then P:=TrimRight(P)+LineEnding+'\begin{document}';
      if P=Document.Preamble then Exit;
      RecordVisualEdit;
      Document.Preamble:=P; Document.ParseFile(Document.Source); BuildCards;
      if not Document.PreambleOnly and (Document.Ending = '') then Document.Ending := LineEnding + '\end{document}' + LineEnding;
      Modified := True;
      UpdateTitle;
      if FormulaBox.Visible then LoadEquation;
      QueuePreview;
      Applied:=True;
    end;
  finally
    if D.PackageSourcesChanged and not Applied then begin
      InvalidateProjectContext;
      if FPagedView<>nil then FPagedView.Recompile(Engine.Text)
      else begin BuildCards; QueuePreview; end;
    end;
    D.Free;
  end;
end;

procedure TMainForm.ShowText(const Title, Value: string);
var D: TForm; M: TMemo;
begin
  D := TForm.CreateNew(Self);
  try
    D.Caption := Title;
    D.SetBounds(100, 100, 850, 550);
    D.Position := poOwnerFormCenter;
    M := TMemo.Create(D);
    M.Parent := D;
    M.Align := alClient;
    M.ReadOnly := True;
    M.ScrollBars := ssBoth;
    M.WordWrap := False;
    M.Font.Name := 'monospace';
    M.Text := Value;
    ApplyTheme(D); D.ShowModal;
  finally
    D.Free;
  end;
end;

procedure TMainForm.LogClick(Sender: TObject);
begin
  if FSplitView<>nil then ShowText('LaTeX compiler log',FSplitView.CompilerLog)
  else ShowText('LaTeX compiler log', LastLog);
end;

procedure TMainForm.EngineChanged(Sender: TObject);
var Linked:TLinkedSource; P:TTeXProject; Path:string; SourcePos,Local,Index:Integer;
begin
  if FLoading or FSwitchingDocument or FUpdatingRibbon then Exit;
  FinishInput;
  CheckPreviewTools; ClearDiagramPreviews;
  if FSplitView<>nil then begin FSplitView.LoadDocument(FileName,DocumentDirectory,Engine.Text); Exit; end;
  CurrentVisualEditor.FinishCommand;
  if not SyncLinkedSource then Exit;
  Linked:=LinkedProject;
  if (Linked<>nil) and (Linked.Engine<>Engine.Text) then begin
    if FPagedView<>nil then SourcePos:=FPagedView.SourceOffset
    else begin
      Local:=FormulaEditor.SourceCaret;
      if Editor.Visible then Local:=EditorCaretOffset(Editor);
      SourcePos:=Document.SourceOffset(ActiveBlock,Local);
    end;
    Path:=Linked.FileAt(SourcePos,Local); P:=Project;
    try Linked.Refresh(P); finally P.Free; end;
    Document.ParseFile(Linked.Text); SourcePos:=Linked.ViewOffset(Path,Local);
    if SourcePos<0 then SourcePos:=Length(Document.Preamble);
    Document.History.Clear; FReblockQueued:=False;
    RefreshProjectContext;
    if FPagedView<>nil then begin
      LoadPagedDocument;
      FPagedView.SetSourceSelection(SourcePos,SourcePos); UpdateLinkedBoundaries;
    end else begin
      BuildCards; Document.LocateOffset(SourcePos,Index,Local);
      if Index>=0 then begin EditBlock(Index); FormulaEditor.SetSourceCaret(Local); end;
    end;
  end;
  if FormulaBox.Visible then LoadEquation;
  QueuePreview;
end;

procedure TMainForm.Closing(Sender: TObject; var CanClose: Boolean);
var I,Index:Integer;
begin
  if ToolJobBusy then begin FCloseAfterTool:=True; CancelToolJob; CanClose:=False; Exit; end;
  FinishInput;
  Index:=FSessionIndex; CanClose:=True;
  for I:=0 to FSessions.Count-1 do begin SwitchDocument(I); if not MayDiscard then begin CanClose:=False; Break; end; end;
  if not CanClose then SwitchDocument(Index);
end;

finalization
  { Reap the TeX lookup process while the widget set still handles child signals. }
  CloseTeXFileSearch;
end.
