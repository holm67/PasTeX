{ SPDX-License-Identifier: GPL-3.0-or-later }
procedure TMainForm.GoToClick(Sender:TObject);
var A,Offset,Page,Count:Integer; X,Y:Double; Contents:string; Source:TSynEdit;
begin
  FinishInput;
  Source:=nil; Page:=0; Count:=0;
  if FSplitView<>nil then begin
    Source:=FFullSource.SourceEditor; Count:=FSplitView.Preview.PageCount;
    FSplitView.Preview.ViewLocation(Page,X,Y);
  end else if PluginSourceActive then Source:=Editor
  else if FPagedView<>nil then begin Count:=FPagedView.PageCount; Page:=FPagedView.CurrentPage; end;
  if Source<>nil then begin Contents:=Source.Text; Offset:=EditorCaretOffset(Source); end
  else begin Contents:=Document.Source; ReadDocumentSelection(A,Offset); end;
  if not ChooseLocation(Self,Contents,Offset,Page,Count) then Exit;
  if Page>0 then begin
    if FPagedView<>nil then FPagedView.RevealPage(Page)
    else if FSplitView<>nil then FSplitView.Preview.Reveal(Page,0,0);
  end else if Source<>nil then begin
    SetEditorSelection(Source,Contents,Offset,Offset); Source.EnsureCursorPosVisible;
    if Source.CanFocus then Source.SetFocus;
  end else if (Offset>Document.BodyEnd) or ((Offset<Length(Document.Preamble)) and
    ((FPagedView<>nil) or (FPreambleFields.DisplayOffset(Offset)<0))) then begin
    FullSourceClick(nil); FFullSource.SetSelection(Offset,Offset); FFullSource.RevealOffset(Offset);
  end else begin
    if FPagedView=nil then FPreviewOnly:=False;
    SelectDocumentRange(Offset,Offset,False);
    RevealSearchResult;
    ReturnFromSearch(nil); SyncFullSource;
  end;
  UpdateStatusBar;
end;

procedure TMainForm.FindClick(Sender:TObject);
begin
  FinishInput;
  if FSearch=nil then begin
    FSearch:=TDocumentSearch.Create(Self);
    FSearch.OnRead:=@ReadSearch; FSearch.OnApply:=@ApplySearch;
    FSearch.OnReturn:=@ReturnFromSearch;
  end;
  FSearch.Run(TFindAction(TComponent(Sender).Tag));
end;

procedure TMainForm.ReadSearch(var Doc:TSearchDocument);
begin
  if FSplitView<>nil then begin Doc.Editor:=FFullSource.SourceEditor; Exit; end;
  if PluginSourceActive then begin Doc.Editor:=Editor; Exit; end;
  if (LinkedProject<>nil) and LinkedProject.Expanded and
    ((Doc.Editor<>nil) or not (FPreambleEditing or Document.PreambleOnly)) then
    Doc.PrepareAll:=@LinkedProject.ReplaceAll;
  if Doc.Editor<>nil then Exit;
  if (FPreambleEditing or Document.PreambleOnly) and (PreambleEditor<>nil) then begin
    Doc.Scope:='Find in preamble';
    Doc.Text:=PreambleEditor.Formula; Doc.Limit:=Length(Doc.Text);
    PreambleEditor.GetSourceSelection(Doc.Anchor,Doc.Focus); Exit;
  end;
  Doc.Scope:='Find in body source';
  Doc.Text:=Document.Source; Doc.First:=Length(Document.Preamble); Doc.Limit:=Document.BodyEnd;
  ReadDocumentSelection(Doc.Anchor,Doc.Focus);
end;

procedure TMainForm.ApplySearch(const Doc:TSearchDocument; ChangedText:Boolean);
var A,B:Integer;
begin
  if Doc.Editor<>nil then Exit;
  A:=Doc.Anchor; B:=Doc.Focus;
  if (FPreambleEditing or Document.PreambleOnly) and (PreambleEditor<>nil) then begin
    if ChangedText then PreambleEditor.ReplaceSource(Doc.Text,B);
    PreambleEditor.SetSourceSelection(A,B);
  end else begin
    if FPagedView=nil then FPreviewOnly:=False;
    if ChangedText then ApplyDocumentSource(Doc.Text,A,B);
    SelectDocumentRange(A,B,False);
  end;
  RevealSearchResult;
  SyncFullSource; UpdateStatusBar;
end;

procedure TMainForm.RevealSearchResult;
begin
  if FPagedView<>nil then Exit;
  if FPreambleEditing and (PreambleEditor<>nil) then
    RevealDocumentPoint(PreambleEditor.CaretPoint+FPreamblePanel.DocumentOrigin)
  else if Editor.Visible and (ActiveBlock>=0) then begin
    Editor.EnsureCursorPosVisible;
    RevealDocumentPoint(Cards[ActiveBlock].Panel.DocumentOrigin+Point(Editor.CaretXPix,Editor.CaretYPix));
  end else RevealVisualCaret;
end;

procedure TMainForm.ReturnFromSearch(Sender:TObject);
var Target:TWinControl;
begin
  if FSplitView<>nil then Target:=FFullSource.SourceEditor
  else if Editor.Visible and not FPreambleEditing then Target:=Editor
  else Target:=CurrentVisualEditor;
  if (Target<>nil) and Target.CanFocus then Target.SetFocus;
end;
