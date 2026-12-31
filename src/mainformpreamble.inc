{ SPDX-License-Identifier: GPL-3.0-or-later }
function TMainForm.PreambleAvailable:Boolean;
begin Result:=Trim(Document.Preamble)<>''; end;
function TMainForm.PreambleContentVisible:Boolean;
begin Result:=not PluginSourceActive and (Document.PreambleOnly or (FPreambleExpanded and not FPreviewOnly and PreambleAvailable)); end;
procedure TMainForm.SetPreambleExpanded(Value:Boolean);
begin
  if Value=FPreambleExpanded then Exit;
  if not Value and FPreambleEditing and not Document.PreambleOnly then begin
    PreambleEditor.FinishCommand; FPreambleEditing:=False;
    if FormulaBox.Visible and FormulaEditor.CanFocus then FormulaEditor.SetFocus else if Scroll.CanFocus then Scroll.SetFocus;
  end;
  FPreambleExpanded:=Value;
  if Value then RefreshPreambleEditor;
  if not FLoading then LayoutCards(nil);
end;
procedure TMainForm.TogglePreamble(Sender:TObject);
begin SetPreambleExpanded(not FPreambleExpanded); end;
procedure TMainForm.UpdatePreambleVisibility(ScrollPosition:Integer);
var Y:Integer; ToggleCaption:string; WasVisible:Boolean;
  function NearViewport(Panel:TPreviewPanel):Boolean;
  begin
    Y:=Panel.DocumentOrigin.Y-ScrollPosition;
    Result:=(Y+Panel.Height>=-Scroll.ClientHeight) and (Y<=Scroll.ClientHeight*2);
  end;
begin
  if (FPreamblePanel=nil) or (PreambleEditor=nil) then Exit;
  WasVisible:=FPreamblePanel.Visible and PreambleEditor.Visible;
  PreambleEditor.Visible:=PreambleContentVisible;
  FPreamblePanel.SyncScrollPosition;
  FPreamblePanel.Visible:=PreambleContentVisible and NearViewport(FPreamblePanel);
  { Keep this editable widget's handle stable. Destroying its off-screen
    parent can lose Qt/GTK child visibility and focus when it returns. }
  if FPreamblePanel.Visible and not WasVisible then PreambleEditor.Invalidate;
  FPreambleToggle.SyncScrollPosition;
  if FPreambleExpanded then ToggleCaption:='Preamble  [hide]' else ToggleCaption:='Preamble  [show]';
  if FPreambleToggle.SeparatorCaption<>ToggleCaption then begin
    FPreambleToggle.SeparatorCaption:=ToggleCaption; FPreambleToggle.Invalidate;
  end;
  { This small header is navigation, not an evictable paragraph preview.
    Keep it available even when every existing option is handled by the form. }
  FPreambleToggle.Visible:=not PluginSourceActive and PreambleAvailable and not Document.PreambleOnly and not FPreviewOnly;
  FBodySeparator.SyncScrollPosition;
  FBodySeparator.Visible:=not Document.PreambleOnly and PreambleContentVisible and not FPreviewOnly and NearViewport(FBodySeparator);
end;
function TMainForm.CurrentVisualEditor:TMathEditor;
begin
  if FPagedView<>nil then Result:=FPagedView.VisualEditor
  else if FPreambleEditing and (PreambleEditor<>nil) then Result:=PreambleEditor else Result:=FormulaEditor;
end;
function TMainForm.BodyEditor:TMathEditor;
begin
  if FPagedView<>nil then Result:=FPagedView.VisualEditor else Result:=FContinuousEditor;
end;
function TMainForm.BodyEditing:Boolean;
begin Result:=(FPagedView<>nil) or FormulaBox.Visible; end;
procedure TMainForm.RefreshPreambleEditor;
var SourceCaret,Caret:Integer; WasLoading:Boolean;
begin
  if FPreambleFields=nil then FPreambleFields:=TEditablePreamble.Create;
  if PreambleEditor=nil then begin
    FPreambleToggle:=TPreviewPanel.Create(Self); FPreambleToggle.Parent:=Scroll;
    FPreambleToggle.Name:='PreambleToggle'; FPreambleToggle.BevelOuter:=bvNone;
    FPreambleToggle.ParentBackground:=False; FPreambleToggle.Color:=PaperColor;
    FPreambleToggle.Cursor:=crHandPoint; FPreambleToggle.OnClick:=@TogglePreamble;
    FPreambleToggle.Hint:='Show or hide editable preamble commands'; FPreambleToggle.ShowHint:=True;
    FPreamblePanel:=TPreviewPanel.Create(Self); FPreamblePanel.Parent:=Scroll;
    FPreamblePanel.BevelOuter:=bvNone; FPreamblePanel.ParentBackground:=False;
    FPreamblePanel.Color:=PaperColor;
    PreambleEditor:=TMathEditor.Create(FPreamblePanel); PreambleEditor.Parent:=FPreamblePanel;
    PreambleEditor.PopupMenu:=EditPopup;
    PreambleEditor.CodeOnly:=True; PreambleEditor.DefinitionsInCode:=True;
    PreambleEditor.Hint:='Preamble commands · edit definitions in orange boxes or other code in gray boxes';
    PreambleEditor.ShowHint:=True; PreambleEditor.OnChange:=@PreambleChanged;
    PreambleEditor.OnSelectionChange:=@PreambleSelected; PreambleEditor.OnEnter:=@PreambleSelected;
    PreambleEditor.OnLayout:=@LayoutCards; PreambleEditor.OnBoundary:=@PreambleBoundary;
    PreambleEditor.OnUndo:=@UndoClick; PreambleEditor.OnRedo:=@RedoClick;
    PreambleEditor.OnSourceLink:=@VisualLinkClick;
    FBodySeparator:=TPreviewPanel.Create(Self); FBodySeparator.Parent:=Scroll;
    FBodySeparator.Name:='BodySeparator'; FBodySeparator.BevelOuter:=bvNone;
    FBodySeparator.ParentBackground:=False; FBodySeparator.Color:=PaperColor;
    FBodySeparator.SeparatorCaption:='Document body';
  end;
  PreambleEditor.ConfigureSourceFont(WrappedEditor.Font);
  { Typing updates the source projection before the deferred context refresh.
    The directory and engine can also change without changing that projection. }
  PreambleEditor.SetContext(Document.Preamble,DocumentDirectory,Engine.Text,'',False);
  SourceCaret:=0;
  if (FPreambleFields.Source<>Document.Preamble) or (FPreambleFields.WholeSource<>Document.PreambleOnly) then begin
    if FPreambleEditing then SourceCaret:=FPreambleFields.SourceOffset(PreambleEditor.SourceCaret);
    FPreambleFields.Load(Document.Preamble,Document.PreambleOnly);
  end;
  { Full-source navigation needs the offsets even while the preamble is
    collapsed. Build the editable definitions only when the panel opens. }
  if not (FPreambleExpanded or Document.PreambleOnly) or (PreambleEditor.Formula=FPreambleFields.Text) then Exit;
  WasLoading:=FLoading; FLoading:=True;
  try
    PreambleEditor.LoadParagraph(FPreambleFields.Text,nil);
    Caret:=FPreambleFields.DisplayOffset(SourceCaret); PreambleEditor.SetSourceCaret(Max(0,Caret));
  finally FLoading:=WasLoading; end;
end;
procedure TMainForm.PreambleSelected(Sender:TObject);
begin
  if FLoading then Exit; SetPreambleExpanded(True); FPreambleEditing:=True; ClearDocumentSelection;
  RefreshFontControls; UpdateContextTabs(False,False,False,False); SyncFullSource; UpdateStatusBar;
end;
procedure TMainForm.PreambleChanged(Sender:TObject);
var SourceCaret,SavedScroll,Index,Offset:Integer; Before,After:string;
begin
  if FLoading or FRestoringHistory then Exit;
  Before:=Document.Preamble; After:=FPreambleFields.Apply(PreambleEditor.Formula,PreambleEditor.SourceCaret,SourceCaret);
  if After=Before then begin
    if PreambleEditor.Formula<>FPreambleFields.Text then begin
      FLoading:=True;
      try
        PreambleEditor.LoadParagraph(FPreambleFields.Text,nil);
        PreambleEditor.SetSourceCaret(Max(0,FPreambleFields.DisplayOffset(SourceCaret)));
      finally FLoading:=False; end;
    end;
    Exit;
  end;
  FPreambleEditing:=True; RecordVisualEdit(FPreambleFields.SourceOffset(PreambleEditor.EditCaretBefore));
  SavedScroll:=Scroll.VertScrollBar.Position; Document.Preamble:=After; Modified:=True;
  { Keep the lightweight source projection current so undo can restore the
    visible text before deferred package/font processing runs. }
  FPreambleFields.Load(After,Document.PreambleOnly);
  if PreambleEditor.Formula<>FPreambleFields.Text then begin
    FLoading:=True;
    try PreambleEditor.LoadParagraph(FPreambleFields.Text,nil); PreambleEditor.SetSourceCaret(Max(0,FPreambleFields.DisplayOffset(SourceCaret)));
    finally FLoading:=False; end;
  end;
  if Document.PreambleOnly and CompilableTeXDocument(After) then begin
    Document.ParseFile(After); BuildCards; Document.LocateOffset(SourceCaret,Index,Offset);
    if SourceCaret<Length(Document.Preamble) then begin
      FPreambleEditing:=True; PreambleEditor.SetSourceCaret(Max(0,FPreambleFields.DisplayOffset(SourceCaret)));
    end else begin EditBlock(Index); FormulaEditor.SetSourceCaret(Offset); end;
    UpdateTitle; QueuePreview; Exit;
  end;
  { Rebuild package registries only after typing pauses, not for every key. }
  FPreambleRefreshDue:=GetTickCount64+400; Pending:=True; Due:=FPreambleRefreshDue+350; Inc(Revision);
  FPreambleEditing:=True; UpdateTitle; SyncFullSource; LayoutCards(nil);
  UpdateContextTabs(False,False,False,False);
  SetPreviewScroll(Scroll,Scroll.HorzScrollBar.Position,SavedScroll);
end;
procedure TMainForm.PreambleBoundary(Sender:TObject; Direction:Integer; Merge:Boolean);
begin
  if (Direction<0) or Document.PreambleOnly then Exit; FPreambleEditing:=False; EditBlock(0);
  FormulaEditor.SetSourceCaret(0); if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
end;
procedure TMainForm.RefreshFontControls;
var Visual:TMathEditor;
begin
  Visual:=CurrentVisualEditor; if Visual<>nil then UpdateFontControls(Visual.SelectionTextState);
end;
procedure TMainForm.UpdateFontControls(const Selection:TTeXTextSelection);
var Style:TTeXTextStyle; HasStyle,WasUpdating:Boolean; I,Family,Size:Integer;
    Button:TSpeedButton; Item:TMenuItem; Group:TWinControl; StyleName:string;
  procedure SyncStyle(B:TSpeedButton; Menu:TMenuItem; const Command:string);
  begin
    B.Enabled:=HasStyle; Menu.Enabled:=HasStyle;
    SetButtonDown(B,TextSelectionStyleActive(Selection,Command));
    SetMenuChecked(Menu,B.Down);
  end;
begin
  if (FFamilyChoice=nil) or (FSizeChoice=nil) then Exit;
  HasStyle:=Selection.Valid; Style:=Selection.Style;
  SyncStyle(HomeTextBoldButton,BoldMenuItem,'\textbf');
  SyncStyle(HomeTextItalicButton,ItalicMenuItem,'\textit');
  Group:=HomeTextBoldButton.Parent;
  for I:=0 to Group.ControlCount-1 do if Group.Controls[I] is TCommandRibbonButton then begin
    Button:=TSpeedButton(Group.Controls[I]);
    Item:=TCommandRibbonButton(Button).MenuCommand;
    StyleName:=MenuTextStyle(Item);
    if StyleName<>'' then SyncStyle(Button,Item,StyleName);
  end;
  Family:=-1; Size:=-1;
  if HasStyle then begin
    if Style.Family=Style.Roman then Family:=0
    else if Style.Family=Style.Sans then Family:=1 else if Style.Family=Style.Mono then Family:=2;
    { LaTeX size names such as large, Large and LARGE are case-sensitive. }
    if Style.SizeName='normalsize' then Size:=4
    else for I:=0 to FSizeChoice.Items.Count-2 do
      if FSizeChoice.Items[I]=Style.SizeName then begin Size:=I; Break; end;
    if (Size<0) and (Style.Points>0) then Size:=FSizeChoice.Items.Count-1;
  end;
  WasUpdating:=FUpdatingRibbon; FUpdatingRibbon:=True;
  try
    FFamilyChoice.Enabled:=HasStyle; FSizeChoice.Enabled:=HasStyle;
    if FFamilyChoice.ItemIndex<>Family then FFamilyChoice.ItemIndex:=Family;
    if FSizeChoice.ItemIndex<>Size then FSizeChoice.ItemIndex:=Size;
  finally FUpdatingRibbon:=WasUpdating; end;
end;
procedure TMainForm.UpdateParagraphControl(const Style:string);
var I,Index:Integer; WasUpdating:Boolean;
begin
  if FParagraphMenu=nil then Exit;
  Index:=-1;
  for I:=0 to FParagraphMenu.Count-1 do
    if FParagraphMenu[I].Hint=Style then begin Index:=I; Break; end;
  if FParagraphChoice.ItemIndex=Index then Exit;
  WasUpdating:=FUpdatingRibbon; FUpdatingRibbon:=True;
  try FParagraphChoice.ItemIndex:=Index; finally FUpdatingRibbon:=WasUpdating; end;
end;
procedure TMainForm.FormattingAction(Sender:TObject);
var Commenting:Boolean; Visual:TMathEditor; A,B,AO,BO,I,L,R,NewA,NewB:Integer;
    Root:TMathNode; S,Value,Command:string; Formatted:TStringArray;
begin
  FinishInput;
  Commenting:=(Sender is TMenuItem) and (TMenuItem(Sender).Hint='@comment');
  Command:='@all';
  if FPreambleEditing then begin if Commenting then PreambleEditor.ToggleComment; Exit; end;
  if DocumentSelectionBounds(A,AO,B,BO) and (A<>B) then begin
    if Commenting then begin ReplaceDocumentSelection(ToggleSourceComment(SelectedDocumentText)+LineEnding); Exit; end;
    { Read all declaration prefixes from the same source revision. }
    SetLength(Formatted,B-A+1);
    for I:=A to B do begin
      S:=Document.Blocks[I]; L:=0; R:=Length(S); if I=A then L:=AO; if I=B then R:=BO;
      Root:=ParseParagraph(S,SelectionCommands(I));
      try
        Value:=ProseFragment(Root,S,0,L); NewA:=Length(Value);
        Value:=Value+ProseFragment(Root,S,L,R,Command); NewB:=Length(Value);
        Value:=Value+ProseFragment(Root,S,R,Length(S)); CompactProseFormatting(Value,NewA,NewB);
      finally Root.Free; end;
      Formatted[I-A]:=Value; if I=A then AO:=NewA; if I=B then BO:=NewB;
    end;
    RecordVisualEdit;
    for I:=A to B do Document.Blocks[I]:=Formatted[I-A];
    BuildCards; EditBlock(B); FSelectionStartBlock:=A; FSelectionStartOffset:=AO;
    FSelectionEndBlock:=B; FSelectionEndOffset:=BO; FormulaEditor.SetSourceCaret(BO); UpdateDocumentSelection;
    Modified:=True; UpdateTitle; QueuePreview; Exit;
  end;
  if Editor.Visible then begin
    EditorSelectionRange(Editor,A,B);
    S:=Editor.Text;
    if A=B then begin
      if not Commenting then Exit;
      A:=EditorPointOffset(Editor,Point(1,Editor.CaretY)); B:=A+Length(Editor.Lines[Editor.CaretY-1]);
    end;
    Root:=ParseParagraph(S,SelectionCommands(ActiveBlock));
    try
      Value:=ProseFragment(Root,S,0,A); NewA:=Length(Value);
      if Commenting then begin
        if (Value<>'') and (Value[Length(Value)]<>#10) then Value:=Value+LineEnding;
        Value:=Value+ToggleSourceComment(Copy(S,A+1,B-A))+LineEnding;
      end else Value:=Value+ProseFragment(Root,S,A,B,Command);
      NewB:=Length(Value); Value:=Value+ProseFragment(Root,S,B,Length(S));
      CompactProseFormatting(Value,NewA,NewB);
    finally Root.Free; end;
    ReplaceEditorText(Editor,S,Value,NewA,NewB);
    if Editor.CanFocus then Editor.SetFocus; Exit;
  end;
  if not BodyEditing then EquationModeClick(nil);
  Visual:=CurrentVisualEditor;
  if Commenting then Visual.ToggleComment else Visual.ClearTextFormatting;
  RefreshFontControls; if Visual.CanFocus then Visual.SetFocus;
end;
