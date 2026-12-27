unit FullSourceForm;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, Types, Graphics, Forms, Controls, StdCtrls, ExtCtrls, SynEdit,
  DocumentSearch, SynEditTypes, SynEditWrappedView, SynHighlighterTeX, SynEditKeyCmds, LCLType, UITheme, SourceRanges, SourceSelectionMarkup, SourceLinkMarkup, SourceFonts, LazUTF8;
type
  TFullSourceChange=procedure(Sender:TObject; const Source:string) of object;
  TFullSourceForm=class(TForm)
    Toolbar:TPanel;
    SaveButton,CloseButton,PreviewPositionButton,ShowPreviewButton:TButton;
    SourceEditor:TSynEdit;
    Highlighter:TSynTeXSyn;
    procedure CloseClick(Sender:TObject);
    procedure SaveClick(Sender:TObject);
    procedure LocateClick(Sender:TObject);
    procedure SourceChanged(Sender:TObject);
    procedure SourceStatus(Sender:TObject; Changes:TSynStatusChanges);
  private
    FUpdating:Boolean;
    FSearch:TDocumentSearch;
    FWrap:TLazSynEditLineWrapPlugin;
    FRangeMarkup:TSourceSelectionMarkup;
    FRanges:TSourceRanges;
    FRangeAnchor,FRangeFocus:Integer;
    FPreferredFont,FSourceText,FNormalized:string;
    procedure RecordText(const Source,Buffer:string);
    procedure ReplaceText(const Source:string; Anchor,Focus:Integer);
    procedure ReadSearch(var Doc:TSearchDocument);
    procedure SearchKey(Sender:TObject; var Key:Word; Shift:TShiftState);
    procedure SearchApplied(const Doc:TSearchDocument; ChangedText:Boolean);
    procedure SourceCommand(Sender:TObject; var Command:TSynEditorCommand; var AChar:TUTF8Char; Data:Pointer);
  protected
    procedure DoHide; override;
  public
    OnSourceChange:TFullSourceChange;
    OnReadSearch:TSearchRead;
    OnSelectionChange,OnSaveRequest,OnLocateSource,OnLocatePreview:TNotifyEvent;
    constructor Create(AOwner:TComponent); override;
    procedure LoadSource(const Source:string; Anchor,Focus:Integer);
    procedure SetSelection(Anchor,Focus:Integer);
    procedure Selection(out Anchor,Focus:Integer);
    function SourceOffset(Offset:Integer):Integer;
    property SourceText:string read FSourceText;
    procedure SetSelectedRanges(const Ranges:TSourceRanges; Anchor,Focus:Integer);
    function SelectedRanges:TSourceRanges;
    procedure RevealOffset(Offset:Integer);
    function ViewOffset:Integer;
    procedure ApplyAppearance(const FontName:string; FontSize:Integer);
  end;
implementation
uses SourceStyle, EditorClipboard, ToolDialogs;
{$R *.lfm}
type TSourceScroll=class(TSynEdit) public property TopView; end;

constructor TFullSourceForm.Create(AOwner:TComponent);
begin
  inherited Create(AOwner); UseNativeSourceFonts(SourceEditor); SourceEditor.SetDefaultKeystrokes; SourceEditor.ResetMouseActions;
  EnableSourceLinks(SourceEditor);
  FWrap:=TWrappedSource.Create(SourceEditor);
  FRangeMarkup:=TSourceSelectionMarkup.Create(SourceEditor); SourceEditor.MarkupManager.AddMarkUp(FRangeMarkup);
  SourceEditor.OnProcessCommand:=@SourceCommand;
  SourceEditor.Options:=SourceEditor.Options+[eoPersistentCaret]-[eoScrollPastEol];
  SourceEditor.Options2:=SourceEditor.Options2+[eoPersistentCaretStopBlink]-[eoScrollPastEolAddPage,eoScrollPastEolAutoCaret];
  KeyPreview:=True; OnKeyDown:=@SearchKey;
  ApplyAppearance(DefaultSourceFont,12);
end;
procedure TFullSourceForm.DoHide;
begin
  if FSearch<>nil then FSearch.Hide;
  inherited DoHide;
end;
procedure TFullSourceForm.SearchKey(Sender:TObject; var Key:Word; Shift:TShiftState);
var Offset,Page:Integer;
begin
  if Parent<>nil then Exit;
  if (Shift=[ssCtrl]) and (Key=VK_G) then begin
    Key:=0; Offset:=SourceOffset(EditorCaretOffset(SourceEditor)); Page:=0;
    if ChooseLocation(Self,FSourceText,Offset,Page,0) then begin
      SetSelection(Offset,Offset); RevealOffset(Offset); SourceEditor.SetFocus;
      if Assigned(OnSelectionChange) then OnSelectionChange(Self);
    end;
    Exit;
  end;
  if (FSearch<>nil) and FSearch.HandleKey(Key,Shift) then Exit;
  if not (((Shift=[ssCtrl]) and (Key in [VK_F,VK_H])) or
    ((Key=VK_F3) and (Shift-[ssShift]=[]))) then Exit;
  if FSearch=nil then begin
    FSearch:=TDocumentSearch.Create(Self); FSearch.Editor:=SourceEditor;
    FSearch.OnRead:=@ReadSearch; FSearch.OnApply:=@SearchApplied;
  end;
  if Key=VK_F then FSearch.Run(faFind)
  else if Key=VK_H then FSearch.Run(faShowReplace)
  else if ssShift in Shift then FSearch.Run(faPrevious) else FSearch.Run(faNext);
  Key:=0;
end;
procedure TFullSourceForm.ReadSearch(var Doc:TSearchDocument);
begin
  if Assigned(OnReadSearch) then OnReadSearch(Doc);
  if FNormalized='' then Exit;
  Doc.Editor:=nil; Doc.Text:=FSourceText; Doc.Limit:=Length(FSourceText);
  Doc.ReadOnly:=SourceEditor.ReadOnly; Selection(Doc.Anchor,Doc.Focus);
end;
procedure TFullSourceForm.SearchApplied(const Doc:TSearchDocument; ChangedText:Boolean);
begin
  FRanges:=nil; FRangeMarkup.SetRanges('',nil);
  if Doc.Editor=nil then begin
    if ChangedText then ReplaceText(Doc.Text,Doc.Anchor,Doc.Focus)
    else SetSelection(Doc.Anchor,Doc.Focus);
    SourceEditor.EnsureCursorPosVisible;
  end;
  if Assigned(OnSelectionChange) then OnSelectionChange(Self);
  if not ChangedText then SetSelection(Doc.Anchor,Doc.Focus);
end;
procedure TFullSourceForm.ApplyAppearance(const FontName:string; FontSize:Integer);
var WasUpdating:Boolean;
begin
  WasUpdating:=FUpdating; FUpdating:=True;
  try
    FPreferredFont:=FontName;
    ApplyTheme(Self); SourceEditor.Font.Name:=SourceFontForText(FontName,FSourceText); SourceEditor.Font.Size:=FontSize;
    SmoothSourceFont(SourceEditor.Font); ApplySourceStyle(SourceEditor);
  finally FUpdating:=WasUpdating; end;
end;
procedure TFullSourceForm.SetSelection(Anchor,Focus:Integer);
var WasUpdating:Boolean;
begin
  WasUpdating:=FUpdating; FUpdating:=True;
  try
    FRanges:=nil; FRangeMarkup.SetRanges('',nil);
    SetEditorSelection(SourceEditor,FSourceText,Anchor,Focus);
  finally FUpdating:=WasUpdating; end;
end;
procedure TFullSourceForm.LoadSource(const Source:string; Anchor,Focus:Integer);
var SavedTop:Integer;
begin
  FUpdating:=True; SavedTop:=SourceEditor.TopLine;
  try
    if (Source<>FSourceText) or (Source='') then begin
      LoadEditorText(SourceEditor,Source);
      RecordText(Source,SourceEditor.Text);
    end;
    SetSelection(Anchor,Focus); SourceEditor.TopLine:=SavedTop;
  finally FUpdating:=False; end;
end;
function TFullSourceForm.SourceOffset(Offset:Integer):Integer;
var P:TPoint;
begin
  if FNormalized='' then Exit(Offset);
  P:=SourceBytePoint(FNormalized,Offset);
  Result:=SourceLineOffset(FSourceText,P.Y)+P.X-1;
end;
procedure TFullSourceForm.Selection(out Anchor,Focus:Integer);
begin
  if Length(FRanges)>0 then begin Anchor:=FRangeAnchor; Focus:=FRangeFocus; Exit; end;
  ReadEditorSelection(SourceEditor,Anchor,Focus);
  Anchor:=SourceOffset(Anchor); Focus:=SourceOffset(Focus);
end;
procedure TFullSourceForm.SetSelectedRanges(const Ranges:TSourceRanges; Anchor,Focus:Integer);
var WasUpdating:Boolean;
begin
  WasUpdating:=FUpdating; FUpdating:=True;
  try SetSelection(Focus,Focus); FRanges:=Copy(Ranges); FRangeAnchor:=Anchor; FRangeFocus:=Focus; FRangeMarkup.SetRanges(FSourceText,FRanges);
  finally FUpdating:=WasUpdating; end;
end;
function TFullSourceForm.SelectedRanges:TSourceRanges;
begin Result:=Copy(FRanges); end;
procedure TFullSourceForm.SourceCommand(Sender:TObject; var Command:TSynEditorCommand; var AChar:TUTF8Char; Data:Pointer);
var I,Caret,R,C:Integer; SelectionText,S,Value,Before:string; Lines,Cells:TStringList;
begin
  if FUpdating or (Length(FRanges)=0) then Exit;
  if (Command<>ecCopy) and (Command<>ecCut) and (Command<>ecPaste) and
     (Command<>ecDeleteChar) and (Command<>ecDeleteLastChar) and (Command<>ecChar) then Exit;
  Before:=FSourceText; SelectionText:=''; R:=-1; C:=-1;
  for I:=0 to High(FRanges) do begin
    if (R>=0) and (FRanges[I].Row<>R) then SelectionText:=SelectionText+LineEnding
    else if (R>=0) then SelectionText:=SelectionText+#9;
    SelectionText:=SelectionText+Trim(Copy(Before,FRanges[I].Start+1,FRanges[I].Finish-FRanges[I].Start)); R:=FRanges[I].Row;
  end;
  if (Command=ecCopy) or (Command=ecCut) then WriteClipboardText(SelectionText);
  if Command=ecCopy then begin Command:=ecNone; Exit; end;
  Value:=''; if Command=ecPaste then Value:=ReadClipboardText else if Command=ecChar then Value:=AChar;
  if (Command=ecPaste) and (Value='') then begin Command:=ecNone; Exit; end;
  Lines:=TStringList.Create; Cells:=TStringList.Create;
  try
    Lines.Text:=Value; Cells.Delimiter:=#9; Cells.StrictDelimiter:=True; S:=Before; Caret:=FRanges[0].Start;
    for I:=High(FRanges) downto 0 do begin
      R:=FRanges[I].Row; C:=FRanges[I].Col; Cells.Clear; if R<Lines.Count then Cells.DelimitedText:=Lines[R];
      SelectionText:=''; if C<Cells.Count then SelectionText:=Cells[C];
      Delete(S,FRanges[I].Start+1,FRanges[I].Finish-FRanges[I].Start); Insert(SelectionText,S,FRanges[I].Start+1);
      if I=0 then Inc(Caret,Length(SelectionText));
    end;
    FRanges:=nil; FRangeMarkup.SetRanges('',nil);
    ReplaceText(S,Caret,Caret);
  finally Cells.Free; Lines.Free; end;
  Command:=ecNone;
end;
procedure TFullSourceForm.ReplaceText(const Source:string; Anchor,Focus:Integer);
begin
  FUpdating:=True;
  try ReplaceEditorText(SourceEditor,FSourceText,Source,Anchor,Focus);
  finally FUpdating:=False; end;
  RecordText(Source,SourceEditor.Text);
end;
procedure TFullSourceForm.RecordText(const Source,Buffer:string);
begin
  { SynEdit has one line ending. Linked files may each use their own. }
  FSourceText:=Source;
  if Source=Buffer then FNormalized:='' else FNormalized:=Buffer;
  SourceEditor.Font.Name:=SourceFontForText(FPreferredFont,Source);
  if not FUpdating and Assigned(OnSourceChange) then OnSourceChange(Self,Source);
end;
procedure TFullSourceForm.SourceChanged(Sender:TObject);
var Buffer,Added:string; A,B,C:Integer;
begin
  if FUpdating then Exit;
  Buffer:=SourceEditor.Text;
  if FNormalized='' then begin RecordText(Buffer,Buffer); Exit; end;
  SourceDifference(FNormalized,Buffer,A,B,C);
  Added:=Copy(Buffer,A+1,C-A);
  A:=SourceOffset(A); B:=SourceOffset(B);
  Added:=MatchSourceBreaks(FSourceText,Added,A,B);
  RecordText(ReplaceSourceRange(FSourceText,A,B,Added),Buffer);
end;
procedure TFullSourceForm.SourceStatus(Sender:TObject; Changes:TSynStatusChanges);
begin
  if FUpdating or not Visible or not SourceEditor.Focused or (Changes*[scCaretX,scCaretY,scSelection]=[]) then Exit;
  FRanges:=nil; if FRangeMarkup<>nil then FRangeMarkup.SetRanges('',nil);
  if Assigned(OnSelectionChange) then OnSelectionChange(Self);
end;
procedure TFullSourceForm.CloseClick(Sender:TObject);
begin Hide; end;
procedure TFullSourceForm.SaveClick(Sender:TObject);
begin if Assigned(OnSaveRequest) then OnSaveRequest(Self); end;
procedure TFullSourceForm.LocateClick(Sender:TObject);
begin
  if Sender=PreviewPositionButton then begin if Assigned(OnLocateSource) then OnLocateSource(Self); end
  else if Assigned(OnLocatePreview) then OnLocatePreview(Self);
end;
procedure TFullSourceForm.RevealOffset(Offset:Integer);
var P:TPoint;
begin
  P:=SourceEditor.TextXYToScreenXY(SourceEditor.LogicalToPhysicalPos(SourceBytePoint(FSourceText,Offset)));
  TSourceScroll(SourceEditor).TopView:=Max(1,TSourceScroll(SourceEditor).TopView+P.Y-Max(1,SourceEditor.LinesInWindow div 3));
end;
function TFullSourceForm.ViewOffset:Integer;
var P,Screen:TPoint;
begin
  P:=SourceEditor.LogicalCaretXY; Screen:=SourceEditor.TextXYToScreenXY(SourceEditor.LogicalToPhysicalPos(P));
  if (Screen.Y<1) or (Screen.Y>SourceEditor.LinesInWindow) then
    P:=SourceEditor.PhysicalToLogicalPos(SourceEditor.ScreenXYToTextXY(Point(1,1)));
  Result:=SourceOffset(EditorPointOffset(SourceEditor,P));
end;
end.
