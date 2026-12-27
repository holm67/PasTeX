{ SPDX-License-Identifier: GPL-3.0-or-later }
function TMainForm.PluginSourceActive:Boolean;
begin
  Result:=(FSessions<>nil) and (FSessionIndex>=0) and (FSessionIndex<FSessions.Count) and
    TOpenDocument(FSessions[FSessionIndex]).PluginSource;
end;
procedure TMainForm.ShowPluginSourceEditor;
begin
  if FPluginSourcePane=nil then begin
    FPluginSourcePane:=TPanel.Create(Self); FPluginSourcePane.Name:='PluginSourcePane'; FPluginSourcePane.Parent:=Self;
    FPluginSourcePane.Align:=alLeft; FPluginSourcePane.Width:=420; FPluginSourcePane.BevelOuter:=bvNone;
    FPluginSourcePane.Constraints.MinWidth:=180;
    FPluginSourceSplit:=TSplitter.Create(Self); FPluginSourceSplit.Parent:=Self; FPluginSourceSplit.Align:=alLeft; FPluginSourceSplit.Width:=6;
    FPluginSourceSplit.Name:='SourcePreviewDivider'; FPluginSourceSplit.Left:=FPluginSourcePane.Width;
    FPluginSourceSplit.MinSize:=180; FPluginSourceSplit.AutoSnap:=False; FPluginSourceSplit.ResizeStyle:=rsUpdate;
    FPluginSourceSplit.OnMoved:=@LayoutCards;
  end;
  FPluginSourceSplit.Left:=FPluginSourcePane.Left+FPluginSourcePane.Width;
  FPluginSourcePane.Visible:=True; FPluginSourceSplit.Visible:=True;
  if SourceTools<>nil then SourceTools.Visible:=False;
  if SourceGrip<>nil then SourceGrip.Visible:=False;
  FLoading:=True;
  try
    Editor.Parent:=FPluginSourcePane; Editor.Align:=alClient; Editor.Highlighter:=nil;
    if Editor.Text<>TOpenDocument(FSessions[FSessionIndex]).PluginText then begin
      LoadEditorText(Editor,TOpenDocument(FSessions[FSessionIndex]).PluginText,True);
    end;
    Editor.Visible:=True; FormulaBox.Visible:=False; ActiveBlock:=-1; FPreambleEditing:=False;
    if FPreamblePanel<>nil then FPreamblePanel.Visible:=False;
    if FPreambleToggle<>nil then FPreambleToggle.Visible:=False;
    if FBodySeparator<>nil then FBodySeparator.Visible:=False;
  finally FLoading:=False; end;
  TMenuItem(FindComponent('ExportPluginTeXMenu')).Visible:=TOpenDocument(FSessions[FSessionIndex]).FormatID<>'';
  StatusText:=TOpenDocument(FSessions[FSessionIndex]).FormatName+' · source and preview'; LayoutCards(nil);
end;
procedure TMainForm.RefreshPluginSource;
var SavedScroll:Integer; Preview,Error:string; S:TOpenDocument;
begin
  FPluginSourceDue:=0; if not PluginSourceActive then Exit;
  SavedScroll:=Scroll.VertScrollBar.Position;
  S:=TOpenDocument(FSessions[FSessionIndex]); S.PluginText:=Editor.Text;
  if S.FormatID='' then S.FormatID:=FindExtensionFormat(S.FileName);
  RenderExtensionDocument(S.FormatID,S.PluginText,DocumentDirectory,Preview,Error);
  Document.ParseFile(Preview); Inc(Revision);
  if FPagedView<>nil then begin FPagedView.Load(Document.Source,DocumentDirectory,'xelatex'); Exit; end;
  BuildCards; RefreshProjectContext; ShowPluginSourceEditor; QueuePreview;
  SetPreviewScroll(Scroll,Scroll.HorzScrollBar.Position,SavedScroll);
  if Error<>'' then StatusText:=Error;
end;
procedure TMainForm.RefreshDocumentFormatMenus;
var Formats:TJSONArray; I:Integer; Info:TJSONObject; Group,Item:TMenuItem; ID:string;
begin
  if FFormatMenu=nil then Exit; FFormatMenu.Clear; Formats:=ExtensionDocumentFormats;
  try
    for I:=0 to Formats.Count-1 do begin
      Info:=Formats.Objects[I]; ID:=Info.Get('key','');
      Group:=TMenuItem.Create(Self); Group.Caption:=Info.Get('name','Source document'); FFormatMenu.Add(Group);
      Item:=TMenuItem.Create(Self); Item.Name:='FormatNew_'+StringReplace(ID,':','_',[rfReplaceAll]);
      Item.Caption:='New'; Item.Hint:=ID; Item.OnClick:=@NewPluginDocumentClick; Group.Add(Item);
      Item:=TMenuItem.Create(Self); Item.Caption:='Open…'; Item.Hint:=ID; Item.OnClick:=@OpenPluginDocumentClick; Group.Add(Item);
    end;
    FFormatMenu.Visible:=Formats.Count>0;
  finally Formats.Free; end;
end;
procedure TMainForm.OpenPluginSource(const Path:string; const FormatID:string);
var Session:TOpenDocument; I:Integer; FullPath,ID,Preview,Error:string; Info:TJSONObject;
begin
  FullPath:=''; if Path<>'' then FullPath:=ExpandFileName(Path);
  for I:=0 to OpenFileCount-1 do if (FullPath<>'') and (OpenFileName(I)=FullPath) then begin SwitchDocument(I); Exit; end;
  ID:=FormatID; if ID='' then ID:=FindExtensionFormat(Path); Info:=ExtensionFormatInfo(ID); Session:=nil;
  try
    try
      Session:=TOpenDocument.Create; Session.PluginSource:=True; Session.Visual:=False;
      if FullPath<>'' then begin
        Session.PluginText:=ReadTeXSourceFile(FullPath,0,fmShareDenyWrite);
        Session.DiskKey:=SourceFingerprint(Session.PluginText);
      end else if Info<>nil then Session.PluginText:=Info.Get('template','');
      Session.FormatID:=ID; Session.FormatName:='Text'; Session.SourceExtension:=Copy(ExtractFileExt(Path),2,MaxInt);
      if Info<>nil then begin
        Session.FormatName:=Info.Get('name','Source document');
        if (Session.SourceExtension='') and (Info.Find('extensions') is TJSONArray) and (Info.Arrays['extensions'].Count>0) then
          Session.SourceExtension:=Info.Arrays['extensions'].Strings[0];
      end;
      if Session.SourceExtension='' then Session.SourceExtension:='txt';
      RenderExtensionDocument(ID,Session.PluginText,ExtractFileDir(FullPath),Preview,Error);
      Session.Document:=TTeXDocument.Create; Session.Document.ParseFile(Preview); Session.FileName:=FullPath;
      Session.EngineIndex:=Engine.Items.IndexOf('xelatex');
      Session.Parking:=TPanel.Create(Self); Session.Parking.Parent:=Self; Session.Parking.Visible:=False;
      FSessions.Add(Session); FileTabs.Tabs.Add('Untitled.'+Session.SourceExtension); Session:=nil; SwitchDocument(FSessions.Count-1);
      if Error<>'' then StatusText:=Error;
    except on E:Exception do MessageDlg(E.Message,mtError,[mbOK],0); end;
  finally Session.Free; Info.Free; end;
end;
procedure TMainForm.OpenPluginDocumentClick(Sender:TObject);
var D:TOpenDialog;
begin
  D:=TOpenDialog.Create(Self);
  try D.Filter:=ExtensionSourceFilter(TMenuItem(Sender).Hint)+'All files|*';
    if D.Execute then OpenPluginSource(D.FileName,TMenuItem(Sender).Hint);
  finally D.Free; end;
end;
procedure TMainForm.NewPluginDocumentClick(Sender:TObject);
begin OpenPluginSource('',TMenuItem(Sender).Hint); end;
procedure TMainForm.FormatPluginSelection(const Command:string);
var Values,Response:TJSONObject; Error,Value,Before:string; A,B:Integer;
begin
  EditorSelectionRange(Editor,A,B);
  Before:=Editor.Text;
  Values:=TJSONObject.Create(['source',Before,'command',Command,'anchor',A,'focus',B]); Response:=nil;
  try
    Response:=RequestDocumentFormat(TOpenDocument(FSessions[FSessionIndex]).FormatID,'format',Values,Error); if Response=nil then Exit;
    Value:=Response.Get('source',Before); if Value=Before then Exit;
    ReplaceEditorText(Editor,Before,Value,Response.Get('anchor',A),Response.Get('focus',B));
  finally Response.Free; Values.Free; end;
end;
