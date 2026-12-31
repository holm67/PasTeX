{ SPDX-License-Identifier: GPL-3.0-or-later }
constructor TOpenDocument.Create;
begin inherited Create; PreviewContext:=TTeXContext.Create; ActiveBlock:=-1; NeedsPreview:=True; Visual:=True; end;
destructor TOpenDocument.Destroy;
var I:Integer;
begin
  for I:=0 to High(Cards) do begin Cards[I].SelectionModel.Free; Cards[I].Panel.Free; end;
  if Wrapped<>nil then Wrapped.Free; if Plain<>nil then Plain.Free;
  Parking.Free; Linked.Free; Document.Free; PreviewContext.Free; inherited Destroy;
end;
{$IFDEF LCLgtk3}
{ Older GTK3 interfaces report close buttons but only draw the label. }
type TDocumentTabPage=class(TGtk3Page)
  const HasCloseButton={$IF DECLARED(CloseButtonVisible)}True{$ELSE}False{$ENDIF};
end;
{$ENDIF}
procedure TMainForm.InitDocumentTabs;
var Session:TOpenDocument; Item:TMenuItem; Popup:TPopupMenu;
begin
  FSessions:=TObjectList.Create(True); FSessionIndex:=0;
  FileTabs:=TTabControl.Create(Self); FileTabs.Name:='DocumentTabs'; FileTabs.Parent:=Self;
  FileTabs.Align:=alTop; FileTabs.Top:=Ribbon.Top+Ribbon.Height;
  FileTabs.Height:=Scale96ToForm({$IFDEF LCLgtk3}40{$ELSE}30{$ENDIF});
  FileTabs.OnChange:=@FileTabChanged; FileTabs.Tabs.Add('Untitled.tex'); FileTabs.TabIndex:=0;
  FTextTabClose:=not (nbcShowCloseButtons in FileTabs.GetCapabilities);
  {$IFDEF LCLgtk3}FTextTabClose:=FTextTabClose or not TDocumentTabPage.HasCloseButton;{$ENDIF}
  FileTabs.Options:=FileTabs.Options+[nboHidePageListPopup];
  if not FTextTabClose then FileTabs.Options:=FileTabs.Options+[nboShowCloseButtons];
  TTabControlNoteBookStrings(FileTabs.Tabs).NoteBook.OnCloseTabClicked:=@FileTabCloseClicked;
  FDragTab:=-1; FPressedCloseTab:=-1;
  FileTabs.OnMouseDown:=@FileTabMouseDown; FileTabs.OnMouseMove:=@FileTabMouseMove; FileTabs.OnMouseUp:=@FileTabMouseUp;
  Popup:=TPopupMenu.Create(Self); FileTabs.PopupMenu:=Popup; Popup.OnPopup:=@FileTabPopup;
  TabMoveLeft:=TMenuItem.Create(Self); TabMoveLeft.Caption:='Move left'; TabMoveLeft.Tag:=-1;
  TabMoveLeft.OnClick:=@MoveFileTabClick; Popup.Items.Add(TabMoveLeft);
  TabMoveRight:=TMenuItem.Create(Self); TabMoveRight.Caption:='Move right'; TabMoveRight.Tag:=1;
  TabMoveRight.OnClick:=@MoveFileTabClick; Popup.Items.Add(TabMoveRight);
  Item:=TMenuItem.Create(Self); Item.Caption:='-'; Popup.Items.Add(Item);
  Item:=TMenuItem.Create(Self); Item.Caption:='Close file'; Item.OnClick:=@CloseFileClick; Popup.Items.Add(Item);
  Session:=TOpenDocument.Create; Session.Document:=Document;
  Session.Parking:=TPanel.Create(Self); Session.Parking.Parent:=Self; Session.Parking.Visible:=False;
  FSessions.Add(Session); StoreDocumentTab;
  Item:=TMenuItem.Create(Self); Item.Caption:='Save all'; Item.OnClick:=@SaveAllClick; Item.ShortCut:=ShortCut(VK_S,[ssCtrl,ssShift,ssAlt]); FileMenu.Insert(FileMenu.Count-2,Item);
  Item:=TMenuItem.Create(Self); Item.Caption:='Close file'; Item.OnClick:=@CloseFileClick; Item.ShortCut:=ShortCut(VK_W,[ssCtrl]); FileMenu.Insert(FileMenu.Count-2,Item);
  Item:=TMenuItem.Create(Self); Item.Caption:='Open linked subfiles…'; Item.OnClick:=@OpenLinkedFiles; FileMenu.Insert(2,Item);
  Item:=TMenuItem.Create(Self); Item.Caption:='Open master document'; Item.OnClick:=@OpenRootClick; FileMenu.Insert(3,Item);
  ApplyTheme(FileTabs);
end;
procedure TMainForm.StoreDocumentTab;
var S:TOpenDocument;
begin
  if (FSessions=nil) or (FSessionIndex<0) or (FSessionIndex>=FSessions.Count) then Exit;
  if not (csDestroying in ComponentState) then FormulaEditor.FinishDefinitionEdit;
  if not (csDestroying in ComponentState) and (FDocumentRefreshDue<>0) then QueuePreview;
  S:=TOpenDocument(FSessions[FSessionIndex]); S.Document:=Document; S.Cards:=Cards;
  S.FileName:=FileName; S.Modified:=Modified;
  if S.PluginSource then S.PluginText:=Editor.Text;
  S.Wrapped:=WrappedEditor; S.Plain:=PlainEditor; S.Editor:=Editor; S.WrapPlugin:=SourceWrap;
  S.Visual:=EquationMode; S.ActiveBlock:=ActiveBlock; S.EngineIndex:=Engine.ItemIndex;
  S.CacheContext:=CacheContext; S.LastLog:=LastLog; S.SourceHeight:=FSourceHeight;
  S.PreambleExpanded:=FPreambleExpanded;
  S.ScrollX:=Scroll.HorzScrollBar.Position; S.ScrollY:=Scroll.VertScrollBar.Position;
  if Document.PreambleOnly and not S.PluginSource then PreambleEditor.GetSourceSelection(S.Anchor,S.Focus)
  else if Editor.Visible then ReadEditorSelection(Editor,S.Anchor,S.Focus)
  else FormulaEditor.GetSourceSelection(S.Anchor,S.Focus);
  S.NeedsPreview:=Pending or (Worker<>nil);
end;
function TMainForm.OpenFileCount:Integer;
begin if FSessions=nil then Result:=0 else Result:=FSessions.Count; end;
function TMainForm.OpenFileName(Index:Integer):string;
begin if Index=FSessionIndex then Result:=FileName else Result:=TOpenDocument(FSessions[Index]).FileName; end;
procedure TMainForm.SwitchDocument(Index:Integer);
var S,Old:TOpenDocument; I:Integer; WasSplit,WasLayoutBusy:Boolean; P:TTeXProject; DirtyFiles:TStringList;
begin
  if FSwitchingDocument or (FSessions=nil) or (Index<0) or (Index>=FSessions.Count) or (Index=FSessionIndex) then Exit;
  if FSearch<>nil then FSearch.Hide;
  FManualPreview:=False;
  WasSplit:=FSplitView<>nil; ExitSplitView;
  if FPluginSourceDue<>0 then RefreshPluginSource;
  if FPagedView<>nil then RestoreContinuousWorkspace;
  FScaleClamped:=False;
  FormulaEditor.FinishCommand;
  ReblockParagraph(0);
  FPreambleRefreshDue:=0;
  StoreDocumentTab;
  S:=TOpenDocument(FSessions[Index]);
  { Refresh linked files before detaching the current editor. A read error
    must leave the active document, histories and controls together. }
  try
    if S.Linked<>nil then begin
      P:=Project(S.Linked); DirtyFiles:=TStringList.Create;
      try
        P.Engine:=Engine.Items[S.EngineIndex];
        S.Linked.Refresh(P);
        if S.Document.Source<>S.Linked.Text then begin
          S.Document.ParseFile(S.Linked.Text); S.ReloadLinked:=True; S.Document.History.Clear;
          S.Linked.ChangedFiles(DirtyFiles); if DirtyFiles.Count>0 then S.Modified:=True;
        end;
      finally DirtyFiles.Free; P.Free; end;
    end;
  except FileTabs.TabIndex:=FSessionIndex; raise; end;
  FSwitchingDocument:=True;
  try
    FLoading:=True; WasLayoutBusy:=FLayoutBusy; FLayoutBusy:=True; Scroll.DisableAlign;
    try
    if FPluginSourcePane<>nil then begin FPluginSourcePane.Visible:=False; FPluginSourceSplit.Visible:=False; end;
    Inc(Revision); if Worker<>nil then Worker.Terminate; Pending:=False;
    Old:=TOpenDocument(FSessions[FSessionIndex]); ClearDocumentSelection;
    FormulaEditor.CancelSelectionDrag; FormulaBox.Visible:=False; FormulaBox.Parent:=Self;
    FormulaEditor.ReleaseRenderCache; FreeAndNil(Old.PreviewContext.NativePageMeasurements);
    Editor.Visible:=False; Editor.Align:=alNone; Editor.Parent:=Old.Parking;
    if SourceTools<>nil then begin SourceTools.Visible:=False; SourceTools.Parent:=Self; end;
    if SourceGrip<>nil then begin SourceGrip.Visible:=False; SourceGrip.Parent:=Self; end;
    for I:=0 to High(Cards) do Cards[I].Detach;
    FSessionIndex:=Index; FileTabs.TabIndex:=Index;
    Document:=S.Document; FileName:=S.FileName; Modified:=S.Modified;
    Cards:=S.Cards; FViewportAfter:=-1;
    CacheContext:=S.CacheContext; LastLog:=S.LastLog;
    WrappedEditor:=S.Wrapped; PlainEditor:=S.Plain; Editor:=S.Editor; SourceWrap:=S.WrapPlugin;
    if Editor=nil then begin
      WrappedEditor:=TSynEdit.Create(Self); Editor:=WrappedEditor; Editor.Parent:=Self;
      Editor.Visible:=False; Editor.SetDefaultKeystrokes; Editor.ResetMouseActions;
      SourceWrap:=TWrappedSource.Create(Editor); UseNativeSourceFonts(Editor); EnableSourceLinks(Editor);
      Editor.Font.Name:=FSourceFontPreference; Editor.Font.Size:=TOpenDocument(FSessions[0]).Wrapped.Font.Size;
      Editor.Highlighter:=Highlighter; Editor.PopupMenu:=EditPopup; Editor.OnChange:=@EditorChanged;
      Editor.OnKeyDown:=@EditorKeyDown; Editor.OnProcessCommand:=@SourceCommandBefore; Editor.OnCommandProcessed:=@SourceCommandAfter;
      Editor.OnStatusChange:=@SourceSelectionChanged; Editor.OnMouseDown:=@SourceMouseDown; Editor.ScrollBars:=ssVertical;
      Editor.Options:=Editor.Options+[eoPersistentCaret]-[eoScrollPastEol];
      Editor.Options2:=Editor.Options2+[eoPersistentCaretStopBlink]-[eoScrollPastEolAddPage,eoScrollPastEolAutoCaret];
    end;
    SetMenuChecked(SourceWrapMenuItem,Editor=WrappedEditor); SetButtonDown(SourceWrapButton,SourceWrapMenuItem.Checked);
    Engine.ItemIndex:=S.EngineIndex; CheckPreviewTools; EquationMode:=S.Visual; FSourceHeight:=S.SourceHeight; FPreambleExpanded:=S.PreambleExpanded;
    ActiveBlock:=-1; FPreambleEditing:=False; FPreviewOnly:=False; FSelectionRevision:=-1; FormulaEditor.InvalidateContext; FSelectionContext.Invalidate;
    FormulaEditor.FormulaSourceMode:=False;
    if FormulaSourceButton<>nil then SetButtonDown(FormulaSourceButton,False);
    if Length(Cards)<=EagerPreviewLimit then for I:=0 to High(Cards) do PreviewImageAt(I);
    RefreshProjectContext; UpdateSourceFonts;
    finally
      try Scroll.EnableAlign; finally FLayoutBusy:=WasLayoutBusy; FLoading:=False; end;
    end;
    RefreshPreambleEditor; UpdateLinkedBoundaries;
    if (Length(Cards)=0) or S.ReloadLinked then BuildCards else UpdatePreviewCards(0);
    S.ReloadLinked:=False;
    if (S.ActiveBlock>=0) and not Document.PreambleOnly and not S.PluginSource then begin
      EditBlock(Min(S.ActiveBlock,Document.Blocks.Count-1));
      if FormulaBox.Visible then FormulaEditor.SetSourceSelection(S.Anchor,S.Focus)
      else SetEditorSelection(Editor,Editor.Text,S.Anchor,S.Focus);
    end;
    LayoutCards(nil); ApplyAppearance;
    if S.PluginSource then ShowPluginSourceEditor else begin Editor.Highlighter:=Highlighter; TMenuItem(FindComponent('ExportPluginTeXMenu')).Visible:=False; end;
    if Document.PreambleOnly and not S.PluginSource then begin
      FPreambleEditing:=True; PreambleEditor.SetSourceSelection(S.Anchor,S.Focus);
    end;
    SetPreviewScroll(Scroll,S.ScrollX,S.ScrollY); UpdateTitle;
    if S.NeedsPreview or (FRealtimeCompile and (Length(Cards)>0) and (Cards[0].Preview.Width=0)) then QueuePreview;
    SyncFullSource(True);
    if FFullSource<>nil then FFullSource.Caption:='Full source — '+ExtractFileName(FileName);
  finally FSwitchingDocument:=False; end;
  if WasSplit and not S.PluginSource then SplitViewClick(nil);
  if S.PageMode and not WasSplit then PagedViewClick(nil);
end;
procedure TMainForm.FileTabChanged(Sender:TObject);
begin if not FLoading and not FSwitchingDocument then SwitchDocument(FileTabs.TabIndex); end;
procedure TMainForm.FileTabCloseClicked(Sender:TObject);
var Index:Integer;
begin
  Index:=FileTabs.Tabs.IndexOfObject(Sender);
  if (Index<0) or (Index>=FSessions.Count) then Exit;
  FDragTab:=-1; FPressedCloseTab:=-1; SetCaptureControl(nil);
  FClosingTab:=TOpenDocument(FSessions[Index]);
  { Do not destroy a tab while its native close-button callback is running. }
  Application.QueueAsyncCall(@CloseFileTabAsync,0);
end;
procedure TMainForm.CloseFileTabAsync(Data:PtrInt);
begin CloseFileTab(nil); end;
procedure TMainForm.CloseFileTab(Sender:TObject);
var Original,Target:TOpenDocument; Index:Integer;
begin
  FinishInput;
  Target:=FClosingTab; FClosingTab:=nil; Index:=FSessions.IndexOf(Target);
  if Index<0 then Exit;
  Original:=TOpenDocument(FSessions[FSessionIndex]); SwitchDocument(Index); CloseFileClick(nil);
  if Original<>Target then begin
    Index:=FSessions.IndexOf(Original); if Index>=0 then SwitchDocument(Index);
  end;
end;
function TMainForm.FileTabCloseHit(X,Y:Integer):Integer;
var Notebook:TCustomTabControl; R:TRect;
begin
  Result:=-1; if not FTextTabClose then Exit;
  Result:=FileTabs.IndexOfTabAt(X,Y); if Result<0 then Exit;
  { The notebook owns the native tab rectangles. }
  Notebook:=TTabControlNoteBookStrings(FileTabs.Tabs).NoteBook;
  R:=Notebook.TabRect(Result);
  Inc(X,FileTabs.ClientOrigin.X-Notebook.ClientOrigin.X);
  if (R.Right<=R.Left) or (X<R.Right-Scale96ToForm(21)) or (X>=R.Right-Scale96ToForm(3)) then Result:=-1;
end;
procedure TMainForm.MoveDocument(FromIndex,ToIndex:Integer);
var Current:TOpenDocument;
begin
  if FSwitchingDocument or (FSessions=nil) or (FromIndex=ToIndex) or
    (FromIndex<0) or (FromIndex>=FSessions.Count) or (ToIndex<0) or (ToIndex>=FSessions.Count) then Exit;
  Current:=TOpenDocument(FSessions[FSessionIndex]); FSwitchingDocument:=True;
  try
    FSessions.Move(FromIndex,ToIndex); FileTabs.Tabs.Move(FromIndex,ToIndex);
    FSessionIndex:=FSessions.IndexOf(Current); FileTabs.TabIndex:=FSessionIndex;
  finally FSwitchingDocument:=False; end;
end;
procedure TMainForm.FileTabMouseDown(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
var Index:Integer;
begin
  Index:=FileTabs.IndexOfTabAt(X,Y); FDragTab:=-1;
  if Index<0 then Exit;
  FPressedCloseTab:=-1;
  if (Button=mbLeft) and (FileTabCloseHit(X,Y)=Index) then begin FPressedCloseTab:=Index; Exit; end;
  SwitchDocument(Index);
  if Button=mbLeft then begin FDragTab:=Index; FDragTabOrigin:=Point(X,Y); SetCaptureControl(FileTabs); end;
end;
procedure TMainForm.FileTabMouseMove(Sender:TObject; Shift:TShiftState; X,Y:Integer);
var Index:Integer;
begin
  if FDragTab<0 then Exit;
  if not (ssLeft in Shift) then begin FDragTab:=-1; SetCaptureControl(nil); Exit; end;
  if Abs(X-FDragTabOrigin.X)+Abs(Y-FDragTabOrigin.Y)<5 then Exit;
  Index:=FileTabs.IndexOfTabAt(X,Y);
  if (Index>=0) and (Index<>FDragTab) then begin MoveDocument(FDragTab,Index); FDragTab:=Index; end;
end;
procedure TMainForm.FileTabMouseUp(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
var Index:Integer;
begin
  if Button<>mbLeft then Exit;
  FDragTab:=-1; SetCaptureControl(nil); Index:=FPressedCloseTab; FPressedCloseTab:=-1;
  if (Index>=0) and (FileTabCloseHit(X,Y)=Index) then FileTabCloseClicked(FileTabs.Tabs.Objects[Index]);
end;
procedure TMainForm.FileTabPopup(Sender:TObject);
begin TabMoveLeft.Enabled:=FSessionIndex>0; TabMoveRight.Enabled:=FSessionIndex<FSessions.Count-1; end;
procedure TMainForm.MoveFileTabClick(Sender:TObject);
begin MoveDocument(FSessionIndex,FSessionIndex+TMenuItem(Sender).Tag); end;
function TMainForm.QueueLinkedFile(const Source:string; Offset:Integer):Boolean;
var Target:string;
begin
  Target:=LinkedTeXInputAt(Source,FileName,Offset); Result:=Target<>'';
  if not Result then Exit;
  if not FileExists(Target) then begin StatusText:='Cannot open subfile: '+Target; Exit; end;
  if FLinkedPath='' then Application.QueueAsyncCall(@OpenLinkedFileAsync,0);
  FLinkedPath:=Target; FLinkedRoot:=TOpenDocument(FSessions[FSessionIndex]).RootName;
  if FLinkedRoot='' then FLinkedRoot:=FileName;
end;
procedure TMainForm.OpenLinkedFileAsync(Data:PtrInt);
var Target,Root:string;
begin
  Target:=FLinkedPath; Root:=FLinkedRoot; FLinkedPath:=''; FLinkedRoot:='';
  if Target='' then Exit;
  LoadDocument(Target);
  if (FileName=Target) and (Root<>'') and (Root<>Target) then begin
    TOpenDocument(FSessions[FSessionIndex]).RootName:=Root; RefreshProjectContext; QueuePreview;
  end;
end;
procedure TMainForm.SourceMouseDown(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
var SourceEditor:TSynEdit; Offset,First,Last:Integer; Source,Target:string;
begin
  if (Button<>mbLeft) or not (ssCtrl in Shift) then Exit;
  SourceEditor:=TSynEdit(Sender); Offset:=SourceLinkOffset(SourceEditor,X,Y);
  Source:=SourceEditor.Text;
  if not QueueLinkedFile(Source,Offset) and TeXHyperlinkAt(Source,Offset,Target,First,Last) then
    GeneratedAction(Self,Target,-1,False);
end;
procedure TMainForm.VisualLinkClick(Sender:TObject; Offset:Integer; var Handled:Boolean);
var First,Last:Integer; Target:string;
begin
  Handled:=QueueLinkedFile(TMathEditor(Sender).Formula,Offset);
  if not Handled then begin
    Handled:=TeXHyperlinkAt(TMathEditor(Sender).Formula,Offset,Target,First,Last);
    if Handled then GeneratedAction(Sender,Target,-1,False);
  end;
end;
procedure TMainForm.PreviewDoubleClick(Sender:TObject);
begin
  if PluginSourceActive then begin if Editor.CanFocus then Editor.SetFocus; Exit; end;
  if ActiveBlock<>TControl(Sender).Tag then EditBlock(TControl(Sender).Tag);
  if FormulaBox.Visible then FormulaEditor.SelectWord;
end;
procedure TMainForm.CloseFileClick(Sender:TObject);
var Index:Integer; S:TOpenDocument;
begin
  FinishInput;
  if not MayDiscard then Exit; Index:=FSessionIndex; StoreDocumentTab;
  ExitSplitView;
  if FSessions.Count=1 then begin
    if Worker<>nil then Worker.Terminate; Inc(Revision);
    FreeAndNil(FPagedView); Scroll.Visible:=True;
    S:=TOpenDocument(FSessions[0]); S.PluginSource:=False; S.PluginText:=''; S.PageMode:=False; S.Visual:=True; EquationMode:=True;
    if FPluginSourcePane<>nil then begin FPluginSourcePane.Visible:=False; FPluginSourceSplit.Visible:=False; end;
    Editor.Highlighter:=Highlighter;
    FreeAndNil(S.Linked); Document.Parse(Starter); FileName:=''; Modified:=False; Document.History.Clear;
    S.RootName:=''; S.DiskKey:=''; S.ObservedHeader:=''; S.ObservedEnding:=''; BuildCards; UpdateTitle; RefreshProjectContext; QueuePreview; Exit;
  end;
  if Index>0 then SwitchDocument(Index-1) else SwitchDocument(1);
  FSwitchingDocument:=True;
  try FSessions.Delete(Index); FileTabs.Tabs.Delete(Index); if FSessionIndex>Index then Dec(FSessionIndex); FileTabs.TabIndex:=FSessionIndex;
  finally FSwitchingDocument:=False; end;
  UpdateTitle;
end;
procedure TMainForm.SaveAllClick(Sender:TObject);
var I,Index:Integer;
begin
  FinishInput; Index:=FSessionIndex;
  for I:=0 to FSessions.Count-1 do begin SwitchDocument(I); if Modified and not SaveDocument(False) then Break; end;
  SwitchDocument(Index);
end;
function TMainForm.Project(Refreshing:TLinkedSource):TTeXProject;
var I:Integer; S:TOpenDocument;
begin
  Result:=TTeXProject.Create; Result.Engine:=Engine.Text;
  for I:=0 to FSessions.Count-1 do begin
    S:=TOpenDocument(FSessions[I]);
    if (S.Linked<>nil) and (S.Linked<>Refreshing) then S.Linked.Sources(Result);
  end;
  for I:=0 to FSessions.Count-1 do begin
    S:=TOpenDocument(FSessions[I]);
    if I=FSessionIndex then Result.SetSource(FileName,FileDocumentSource(S))
    else Result.SetSource(S.FileName,FileDocumentSource(S));
  end;
end;
procedure TMainForm.InvalidateProjectContext;
var I:Integer;
begin
  { Local package contents can change without a document edit. }
  ClearFontSizes; FormulaEditor.InvalidateContext; FSelectionContext.Invalidate; FSelectionRevision:=-1;
  if (FSessions<>nil) and (FSessionIndex>=0) then
    TOpenDocument(FSessions[FSessionIndex]).PreviewContext.Invalidate;
  for I:=0 to High(Cards) do begin
    FreeAndNil(Cards[I].SelectionModel);
    if Cards[I].Draft<>nil then Cards[I].Draft.InvalidateContext;
  end;
end;
procedure TMainForm.RefreshProjectContext;
var P:TTeXProject; Root:string; S:TOpenDocument;
begin
  RefreshAddonChecks;
  FContextPreamble:=Document.Preamble; FEffectivePreamble:=FContextPreamble;
  FProjectBefore:=''; FProjectAfter:=''; FProjectHeader:='';
  if Document.PreambleOnly or (FSessions=nil) then Exit;
  S:=TOpenDocument(FSessions[FSessionIndex]); Root:=S.RootName;
  if Root='' then Root:=TTeXProject.RootFile(Document.Preamble,FileName);
  if ((Root='') or (Root=FileName)) and ((FileName='') or not MayHaveInputs(Document.Preamble)) then Exit;
  P:=Project;
  try
    if (Root<>'') and (Root<>FileName) then begin
      S.RootName:=Root; P.ParentContext(Root,FileName,FEffectivePreamble,FProjectBefore,FProjectAfter);
    end else if FileName<>'' then FEffectivePreamble:=P.Expanded(Document.Preamble,FileName);
  finally P.Free; end;
  if (FEffectivePreamble<>FContextPreamble) or (FProjectBefore<>'') or (FProjectAfter<>'') then
    FProjectHeader:=FEffectivePreamble+FProjectBefore;
end;
function TMainForm.ProjectDelta:Integer;
begin
  if FProjectHeader='' then Result:=0 else Result:=Length(FProjectHeader)-Length(Document.Preamble);
end;
procedure TMainForm.LoadPagedDocument;
begin
  if FContextPreamble<>Document.Preamble then RefreshProjectContext;
  FPagedView.Load(Document.Source,DocumentDirectory,Engine.Text,Document.History,FProjectHeader,FProjectAfter);
  RefreshParagraphStyles(nil);
end;
function TMainForm.ParagraphPreviewJob:TRenderThread;
var P:TTeXProject; Packages:TPackageUses;
begin
  RefreshProjectContext;
  Result:=TRenderThread.Create(FEffectivePreamble,DocumentDirectory,Engine.Text,Revision);
  try
    Packages:=Document.RequiredPackages; P:=nil;
    if puSubfile in Packages then P:=Project;
    Result.UseParagraphs(Document.Blocks,Packages,FProjectBefore,FProjectAfter,P,FileName);
  except Result.Free; raise; end;
end;
function TMainForm.SyncDocumentPackages:string;
var Master:string; Changes:TPackageUses;
begin
  Result:=Document.Preamble;
  { Opening a document establishes its baseline. The compiler gets the full
    dependency set separately, including packages supplied by the project. }
  Changes:=Document.TakePackageChanges;
  if (Changes=[]) or not Modified or FSwitchingDocument or FRestoringHistory or
     not CompilableTeXDocument(Result) then Exit;
  if Result<>FContextPreamble then RefreshProjectContext;
  if FProjectHeader<>'' then Master:=FEffectivePreamble else Master:='';
  Result:=SyncRequiredPackages(Result,Engine.Text,Document.RequiredPackages,Master,Changes);
end;
procedure TMainForm.OpenLinkedFiles(Sender:TObject);
var P:TTeXProject; Links:TStringList; D:TForm; List:TListBox; B:TButton; I,ParentIndex:Integer; Root,Selected:string;
begin
  FinishInput; P:=Project; Links:=TStringList.Create; D:=TForm.CreateNew(Self);
  try
    P.LinkedFiles(FileDocumentSource(TOpenDocument(FSessions[FSessionIndex])),FileName,Links);
    if Links.Count=0 then begin StatusText:='This file has no linked subfiles.'; Exit; end;
    D.Caption:='Open linked subfile'; D.Position:=poMainFormCenter; D.BorderStyle:=bsDialog; D.ClientWidth:=600; D.ClientHeight:=350;
    List:=TListBox.Create(D); List.Parent:=D; List.SetBounds(16,16,568,270); List.Items.Assign(Links); List.ItemIndex:=0;
    B:=TButton.Create(D); B.Parent:=D; B.SetBounds(394,302,90,32); B.Caption:='Open'; B.Default:=True; B.ModalResult:=mrOK;
    B:=TButton.Create(D); B.Parent:=D; B.SetBounds(494,302,90,32); B.Caption:='Cancel'; B.Cancel:=True; B.ModalResult:=mrCancel;
    ApplyTheme(D); if D.ShowModal<>mrOK then Exit; I:=List.ItemIndex; if I<0 then Exit;
    Selected:=Links[I]; ParentIndex:=FSessionIndex; Root:=TOpenDocument(FSessions[ParentIndex]).RootName; if Root='' then Root:=FileName;
    LoadDocument(Selected); if FSessionIndex<>ParentIndex then begin TOpenDocument(FSessions[FSessionIndex]).RootName:=Root; RefreshProjectContext; QueuePreview; end;
  finally D.Free; Links.Free; P.Free; end;
end;
procedure TMainForm.OpenRootClick(Sender:TObject);
var Root:string;
begin
  FinishInput; Root:=TOpenDocument(FSessions[FSessionIndex]).RootName;
  if Root='' then Root:=TTeXProject.RootFile(Document.Preamble,FileName);
  if Root<>'' then LoadDocument(Root) else StatusText:='This file is the master document. Use % !TeX root = main.tex in a subfile.';
end;
procedure TMainForm.UpdateSourceFonts;
var FontName:string; I:Integer;
begin
  if FSourceFontPreference='' then FSourceFontPreference:=DefaultSourceFont;
  FontName:=EffectiveSourceFont(FSourceFontPreference,Document.SourceHasCJK);
  if WrappedEditor<>nil then WrappedEditor.Font.Name:=FontName;
  if PlainEditor<>nil then PlainEditor.Font.Name:=FontName;
  FormulaEditor.ConfigureSourceFont(WrappedEditor.Font);
  if FPagedView<>nil then FPagedView.ConfigureSourceFont(WrappedEditor.Font);
  if PreambleEditor<>nil then PreambleEditor.ConfigureSourceFont(WrappedEditor.Font);
  for I:=0 to High(Cards) do if Cards[I].Draft<>nil then Cards[I].Draft.ConfigureSourceFont(WrappedEditor.Font);
end;
procedure TMainForm.ClearCompiledPreviews;
var I:Integer; Session:TOpenDocument;
  procedure ClearCards(var Items:TParagraphCards);
  var J:Integer;
  begin
    for J:=0 to High(Items) do begin
      if Items[J].Image<>nil then Items[J].Image.ClearPreview;
      Items[J].Preview:=Default(TPreviewContent); FreeAndNil(Items[J].SelectionModel);
      Items[J].Positions:=''; Items[J].LayoutXML:=''; Items[J].LayoutPage:=0;
    end;
  end;
begin
  ClearCards(Cards);
  if FSessions<>nil then for I:=0 to FSessions.Count-1 do if I<>FSessionIndex then begin
    Session:=TOpenDocument(FSessions[I]); ClearCards(Session.Cards); Session.NeedsPreview:=True;
  end;
end;
procedure TMainForm.CompleteParagraphPreview;
var I,Count:Integer; VectorPDF:IVectorDocument; Anchor:TPreviewAnchor;
begin
  if (Worker.Revision=Revision) and not PluginSourceActive and (FPagedView=nil) then
  begin
    Anchor:=CapturePreviewAnchor;
    LastLog := Worker.ErrorText + LineEnding + Worker.LogText;
    if Worker.ErrorText='' then VectorPDF:=OpenVectorDocument(Worker.WorkDir+DirectorySeparator+'preview.pdf');
    if (Worker.ErrorText='') and Worker.PageLayoutOnly and (VectorPDF=nil) then begin
      { If the runtime PDF backend cannot open this output, retry with the
        existing raster pipeline. Unchanged previews remain available. }
      FPreviewRasterFallback:=True; Pending:=True; Due:=0; FreeAndNil(Worker); Exit;
    end;
    if Worker.PageLayoutOnly then Count:=VectorPageCount(VectorPDF) else Count:=Worker.Images.Count;
    if (Worker.ErrorText = '') and (Count <> Length(Cards)) then
      Worker.ErrorText := 'Preview page count does not match paragraphs. Check document structure.';
    if Worker.ErrorText = '' then
    begin
      try
        if (FSessions<>nil) and (FSessionIndex>=0) then
          TOpenDocument(FSessions[FSessionIndex]).PreviewContext.GeneratedBibliography:=Worker.BibliographySource;
        for I := 0 to High(Cards) do
        begin
          FreeAndNil(Cards[I].SelectionModel);
          if Worker.PageLayoutOnly then begin
            if not Cards[I].Preview.LoadVector(VectorPDF,I+1,Worker.DPI) then
              raise Exception.Create('Invalid PDF preview page dimensions.');
          end else begin
            Cards[I].Preview.LoadPNG(Worker.Images[I]);
            Cards[I].Preview.PDF:=VectorPDF; Cards[I].Preview.Page:=I+1;
          end;
          Cards[I].Positions:=Worker.Positions; Cards[I].LayoutXML:=Worker.LayoutXML; Cards[I].LayoutPage:=I+1;
          Cards[I].SourceKey := Document.Blocks[I];
          FreeAndNil(Cards[I].Draft);
          if Cards[I].Image<>nil then begin
            Cards[I].Image.RestoreContent(Cards[I].Preview);
            Cards[I].Image.Surface.SetSourceGraphics(Cards[I].SourceKey);
            Cards[I].Image.Visible:=(I<>ActiveBlock) or not (FormulaBox.Visible or Editor.Visible);
          end;
          Cards[I].PreviewState:=0;
        end;
        FormulaEditor.PreviewFrame:=0;
        if (ActiveBlock>=0) and FormulaBox.Visible then
          FormulaEditor.SetGeneratedPreview(Cards[ActiveBlock].Image,Cards[ActiveBlock].LayoutXML,Cards[ActiveBlock].LayoutPage);
        UpdatePreviewCards(-1);
        LayoutPreview(@Anchor);
        UpdateDocumentSelection;
        StatusText:='Preview ready';
      except
        on E: Exception do Worker.ErrorText := E.Message;
      end;
    end;
    if Worker.ErrorText <> '' then
    begin
      LastLog := Worker.ErrorText + LineEnding + Worker.LogText;
      StatusText := Worker.ErrorText + ' Previous previews may be out of date.';
      UpdatePreviewCards(2); LayoutPreview(@Anchor);
    end;
  end;
  FreeAndNil(Worker);
end;

function BlockStartsWith(const S,Command:string):Boolean;
var P:Integer;
begin
  P:=1; SkipTeXSpace(S,P);
  Result:=(P<=Length(S)) and (S[P]='\') and (ReadTeXCommand(S,P)=Command);
end;

function TMainForm.PreviewGeometry(LayoutWidth,DocumentWidth:Integer; out CardWidth:Integer):Double;
begin
  if FFitWidth then begin
    CardWidth:=Max(100,LayoutWidth-64);
    Result:=(CardWidth-24)/Max(1,PreviewContentWidth);
  end else begin
    CardWidth:=Max(100,Round(Min(940,LayoutWidth-64)*FPreviewPercent/100));
    Result:=Min(FPreviewPercent/100,(CardWidth-24)/Max(1,DocumentWidth));
  end;
end;

procedure TMainForm.UpdatePreviewCards(State:Integer);
var I,First,After,ScrollTop,ScrollBottom,Prepared,DraftWidth,CardWidth,DraftHeight:Integer;
    Probe,Ready:Boolean;
    Directory,Header:string; SharedContext:TTeXContext; NewDraft,AppendixMarker,LargeDocument:Boolean; Zoom:Double;
begin
  Prepared:=0; LargeDocument:=Length(Cards)>EagerPreviewLimit;
  Scroll.DisableAlign;
  try
  if (State>=0) and (FContextPreamble<>Document.Preamble) then RefreshProjectContext;
  FPermanentAvailable:=UseCompiledPreview;
  Header:=FEffectivePreamble; if Header='' then Header:=Document.Preamble;
  DraftWidth:=DocumentPreviewWidth(Header);
  Zoom:=PreviewGeometry(PreviewLayoutWidth(Scroll),DraftWidth,CardWidth);
  DraftWidth:=Max(80,Min(CardWidth-24,Round(DraftWidth*Zoom)));
  Directory:=DocumentDirectory;
  SharedContext:=PreviewContext;
  if SharedContext<>nil then begin
    SharedContext.DeferNativePages:=LargeDocument;
    if State>=0 then SharedContext.Load(Document,Directory,Engine.Text,FProjectHeader,FProjectAfter);
  end;
  ScrollTop:=Scroll.VertScrollBar.Position; ScrollBottom:=ScrollTop+Scroll.ClientHeight;
  First:=0; After:=Length(Cards);
  if (State<0) and (FViewportAfter>=0) then PreviewCardRange(ScrollTop,ScrollBottom,First,After);
  for I:=First to After-1 do begin
    AppendixMarker:=BlockStartsWith(Document.Blocks[I],'appendix');
    if Cards[I].Folded then begin
      if Cards[I].Panel<>nil then Cards[I].Panel.Visible:=False;
      Continue;
    end;
    if FPermanentAvailable and (Cards[I].Preview.Width>0) and (CompareParagraphs(Cards[I].SourceKey,Document.Blocks[I])=0) and
       not AppendixMarker and not Cards[I].PartlyFolded then begin
      Cards[I].PreviewState:=0;
      if Cards[I].Draft<>nil then Cards[I].Draft.Visible:=False;
      if (I<>ActiveBlock) and (Cards[I].Image<>nil) then Cards[I].Image.Visible:=True;
      Continue;
    end;
    if State>0 then Cards[I].PreviewState:=State;
    if Cards[I].PreviewState=0 then Cards[I].PreviewState:=1;
    if not FPermanentAvailable or AppendixMarker then Cards[I].PreviewState:=0;
    if (I=ActiveBlock) and (FormulaBox.Visible or Editor.Visible) then begin
      { Each editor owns its active paragraph. Rebuild the preview when the card is exposed. }
      FreeAndNil(Cards[I].Draft); Cards[I].Image.Visible:=False;
      Continue;
    end;
    if not AppendixMarker and (Prepared>0) and (FPreviewLayoutDeadline<>0) and (GetTickCount64>=FPreviewLayoutDeadline) then begin
      if (State>=0) and (Cards[I].Draft<>nil) then Cards[I].Draft.InvalidateContext;
      Continue;
    end;
    if ((State<0) or LargeDocument) and (I<>ActiveBlock) and
       ((Cards[I].DocumentTop+Max(65,Cards[I].MeasuredHeight)<ScrollTop) or
        (Cards[I].DocumentTop>ScrollBottom) or
        ((Cards[I].DocumentTop=0) and (I>12))) then begin
      { Background refresh must not recreate evicted offscreen cards before
        visible ones. Expensive frames would consume every layout budget. }
      if (State>=0) and (Cards[I].Draft<>nil) then Cards[I].Draft.InvalidateContext;
      Continue;
    end;
    NewDraft:=Cards[I].Draft=nil;
    { Initial card positions are estimates. Let the viewport refresh create
      large-document previews once the scroll range is established. }
    if NewDraft and LargeDocument and (State>=0) then Continue;
    { Paint the opening paragraph in the first refresh. Further cards can
      wait for their fonts without blocking typing or scrolling. }
    Probe:=False;
    if LargeDocument and (I>0) and (FPreviewLayoutDeadline<>0) and (I<>ActiveBlock) and
       (NewDraft or not Cards[I].Draft.Visible) and Document.BlockHasCJK(I) then begin
      if FOutlines=nil then FOutlines:=TOutlineBatch.Create;
      if not FOutlines.CollectReady then Continue;
      Probe:=NewDraft;
    end;
    if NewDraft then begin
      PreviewImageAt(I);
      Cards[I].Draft:=TMathEditor.Create(Cards[I].Panel); Cards[I].Draft.Visible:=not Probe;
      Cards[I].Draft.Parent:=Cards[I].Panel;
      Cards[I].Draft.OnGeneratedAction:=@GeneratedAction; Cards[I].Draft.ReadOnly:=True; Cards[I].Draft.TabStop:=False; Cards[I].Draft.Tag:=I;
      Cards[I].Draft.DeferLayout:=not PluginSourceActive;
      Cards[I].Draft.OnMouseDown:=@PreviewMouseDown; Cards[I].Draft.OnDblClick:=@PreviewDoubleClick; Cards[I].Draft.PopupMenu:=EditPopup;
    end;
    Cards[I].Draft.SetContext(Header,Directory,Engine.Text,'',False);
    Cards[I].Draft.ConfigureSourceFont(WrappedEditor.Font);
    Cards[I].Draft.SetParagraphContext(Document,I,SharedContext,FFoldedSources);
    if NewDraft or (Cards[I].Draft.Formula<>Document.Blocks[I]) then Cards[I].Draft.LoadParagraph(Document.Blocks[I],nil);
    Cards[I].Draft.PreviewFrame:=Cards[I].PreviewState; Cards[I].Draft.Visible:=(I<>ActiveBlock) and not Probe;
    Cards[I].Image.Visible:=False;
    if Cards[I].Draft.LayoutPending then begin
      Cards[I].Draft.PreviewZoom:=Zoom; Cards[I].Draft.TextAreaWidth:=DraftWidth; Cards[I].Draft.Width:=DraftWidth;
      Ready:=True;
      if Probe then Probe:=FOutlines.BeginMeasure;
      try
        DraftHeight:=Cards[I].Draft.PreferredHeight;
      finally
        if Probe then Ready:=FOutlines.EndMeasure;
      end;
      if not Ready then begin
        Cards[I].Draft.ReleaseRenderCache; Cards[I].Draft.RefreshPreview; Inc(Prepared); Continue;
      end;
      Cards[I].MeasuredHeight:=DraftHeight; Cards[I].Estimated:=False; Inc(Prepared);
    end;
    if NewDraft then Cards[I].Draft.Visible:=I<>ActiveBlock;
  end;
  if (ActiveBlock>=0) and FormulaBox.Visible then begin
    FormulaEditor.SetContext(Header,Directory,Engine.Text,'',False);
    FormulaEditor.SetParagraphContext(Document,ActiveBlock,SharedContext,FFoldedSources);
    FormulaEditor.PreviewFrame:=Cards[ActiveBlock].PreviewState;
  end;
  if (State>=0) and (SharedContext<>nil) then RefreshParagraphStyles(nil);
  if (Prepared>0) and (FSelectionStartBlock>=0) and (FSelectionEndBlock<>FSelectionStartBlock) then
    UpdateDocumentSelection;
  finally Scroll.EnableAlign; end;
end;
function TMainForm.DocumentDirectory:string;
var Root:string;
begin
  Root:=FileName;
  if (FSessions<>nil) and (FSessionIndex>=0) then
    if TOpenDocument(FSessions[FSessionIndex]).RootName<>'' then Root:=TOpenDocument(FSessions[FSessionIndex]).RootName;
  Result:=ExtractFileDir(Root); if Result='' then Result:=GetCurrentDir;
end;
procedure TMainForm.NotifyProjectChanged;
var Current,Other:TOpenDocument; Root,OtherRoot:string; I,J:Integer;
begin
  if (FSessions=nil) or (FSessions.Count<2) then Exit;
  Current:=TOpenDocument(FSessions[FSessionIndex]);
  if (Current.ObservedRevision=Document.BlockRevision) and (Current.ObservedHeader=Document.Preamble)
    and (Current.ObservedEnding=Document.Ending) then Exit;
  Current.ObservedRevision:=Document.BlockRevision;
  Current.ObservedHeader:=Document.Preamble; Current.ObservedEnding:=Document.Ending;
  Root:=Current.RootName; if Root='' then Root:=FileName;
  if Root='' then Exit;
  for I:=0 to FSessions.Count-1 do begin
    if I=FSessionIndex then Continue; Other:=TOpenDocument(FSessions[I]); OtherRoot:=Other.RootName;
    if OtherRoot='' then OtherRoot:=Other.FileName; if OtherRoot<>Root then Continue;
    Other.NeedsPreview:=True;
    for J:=0 to High(Other.Cards) do begin
      if (FileName=Root) or MayHaveInputs(Other.Cards[J].SourceKey) or
         HasLabelReferences(Other.Cards[J].SourceKey) then Other.Cards[J].SourceKey:='';
    end;
  end;
end;
procedure TMainForm.GuideClick(Sender:TObject);
var Directory,Path:string; I:Integer;
begin
  Directory:=GetCurrentDir;
  for I:=0 to 10 do begin
    Path:=IncludeTrailingPathDelimiter(Directory)+'docs'+DirectorySeparator+TMenuItem(Sender).Hint;
    if FileExists(Path) then begin LoadDocument(Path); Exit; end;
    if I=0 then Directory:=ExtractFileDir(Application.ExeName) else Directory:=ExtractFileDir(ExcludeTrailingPathDelimiter(Directory));
  end;
  StatusText:='Install the docs folder beside the program or open the TeX manual from the project.';
end;
