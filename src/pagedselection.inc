{ SPDX-License-Identifier: GPL-3.0-or-later }
procedure TPagedEditor.GetSourceSelection(out Anchor,Focus:Integer);
begin
  if FSelectionAnchor>=0 then begin Anchor:=FSelectionAnchor; Focus:=FSelectionFocus; end
  else begin
    VisualEditor.GetSourceSelection(Anchor,Focus);
    if FBlock>=0 then begin Inc(Anchor,BlockOffset(FBlock)); Inc(Focus,BlockOffset(FBlock)); end;
  end;
end;
procedure TPagedEditor.ApplySelection(Editor:TMathEditor; Index:Integer);
var Base,Limit:Integer; Applying:Boolean;
begin
  if FSelectionAnchor<0 then Exit; Base:=BlockOffset(Index); Limit:=Length(FDocument.Blocks[Index]);
  Applying:=FApplyingSelection; FApplyingSelection:=True;
  try
    if (Max(FSelectionAnchor,FSelectionFocus)<Base) or (Min(FSelectionAnchor,FSelectionFocus)>Base+Limit) then Editor.ClearSourceSelection
    else Editor.SetSourceSelection(EnsureRange(FSelectionAnchor-Base,0,Limit),EnsureRange(FSelectionFocus-Base,0,Limit));
  finally FApplyingSelection:=Applying; end;
end;
procedure TPagedEditor.SetSourceSelection(Anchor,Focus:Integer; Activate:Boolean);
var I,Index,Offset:Integer;
begin
  Anchor:=EnsureRange(Anchor,Length(FDocument.Preamble),BodyEnd);
  Focus:=EnsureRange(Focus,Length(FDocument.Preamble),BodyEnd);
  FApplyingSelection:=True;
  try
    if Activate then begin LocateOffset(Focus,Index,Offset); SetActive(Index); end;
    FSelectionAnchor:=Anchor; FSelectionFocus:=Focus;
    for I:=0 to High(FBlocks) do if FBlocks[I].Editor<>nil then ApplySelection(FBlocks[I].Editor,I);
    if FBlock>=0 then begin FLastCaretBlock:=FBlock; FLastCaret:=VisualEditor.SourceCaret; end;
  finally FApplyingSelection:=False; end;
  if not FLoading and Assigned(FOnSelectionChange) then FOnSelectionChange(Self);
end;
function TPagedEditor.SelectedSourceRanges:TSourceRanges;
var I,Base:Integer;
begin
  Result:=nil; if CrossSelection or (FBlock<0) or not VisualEditor.SelectingTableCells then Exit;
  Result:=VisualEditor.SelectedSourceRanges; Base:=BlockOffset(FBlock);
  for I:=0 to High(Result) do begin Inc(Result[I].Start,Base); Inc(Result[I].Finish,Base); end;
end;
function TPagedEditor.CrossSelection:Boolean;
var A,B,AO,BO:Integer;
begin
  Result:=False; if (FSelectionAnchor<0) or (FSelectionAnchor=FSelectionFocus) then Exit;
  LocateOffset(FSelectionAnchor,A,AO); LocateOffset(FSelectionFocus,B,BO); Result:=A<>B;
end;
function TPagedEditor.BlockAt(const Position:TPoint; out Part:Integer):Integer;
var I,J,Distance,Best,BestY:Integer; Bounds:TRect;
begin
  Result:=-1; Part:=0; Best:=MaxInt; BestY:=Low(Integer);
  if (Position.X<FTextBounds[pkBody].Left) or (Position.X>FTextBounds[pkBody].Right) or (pkLandscape in FSheetKinds) then
    for I:=0 to High(FBlocks) do if FBlocks[I].Editor<>nil then begin
      Bounds:=FBlocks[I].Editor.MarginNoteBounds;
      OffsetRect(Bounds,FBlocks[I].Panel.DocumentOrigin.X,FBlocks[I].Panel.DocumentOrigin.Y);
      if PtInRect(Bounds,Position) then Exit(I);
    end;
  for I:=0 to High(FBlocks) do begin
    for J:=0 to Max(0,High(FBlocks[I].Parts)) do begin
      Bounds:=ColumnBounds(I,J);
      Distance:=Max(0,Max(Bounds.Top-Position.Y,Position.Y-Bounds.Bottom));
      if FBlocks[I].Flow.Kind=pkColumn then begin
        Inc(Bounds.Left,10); Dec(Bounds.Right,10);
        Inc(Distance,Max(0,Max(Bounds.Left-Position.X,Position.X-Bounds.Right)));
      end;
      if (Distance=0) and (FBlocks[I].Flow.FloatKind<>'') then begin Part:=J; Exit(I); end;
      if (Distance<Best) or ((Distance=Best) and (Bounds.Top>BestY)) then begin
        Result:=I; Part:=J; Best:=Distance; BestY:=Bounds.Top;
      end;
    end;
  end;
end;
procedure TPagedEditor.DocumentGesture(Sender:TObject; Position:TPoint; Phase:Integer; Shift:TShiftState);
var Index,Offset,Anchor,Focus,X,Y,Part:Integer; P:TPoint; Editor:TMathEditor; Capture:TControl;
begin
  if FApplyingSelection or FLoading or (EditorIndex(Sender)<0) then Exit;
  X:=FScroll.HorzScrollBar.Position; Y:=FScroll.VertScrollBar.Position;
  case Phase of
    0:begin
      { Keep the starting column's transform through button-up. Some
        widget sets release mouse capture before delivering that event. }
      FGestureDelta:=Point(0,0);
      Capture:=GetCaptureControl;
      if (Capture is TColumnView) and (TColumnView(Capture).Editor=Sender) then
        FGestureDelta:=Capture.ClientToScreen(Point(0,0))-TPageText(Sender).ClientToScreen(TColumnView(Capture).Offset);
      Index:=EditorIndex(Sender); Offset:=BlockOffset(Index)+TMathEditor(Sender).SourceCaret;
      if not (ssShift in Shift) or (FSelectionAnchor<0) then FSelectionAnchor:=Offset;
      FSelecting:=True; SetSourceSelection(FSelectionAnchor,Offset,False);
    end;
    1:begin
      if not FSelecting then Exit;
      P:=Position+FGestureDelta-PreviewViewportOrigin(FScroll);
      if P.Y<0 then Dec(Y,18) else if P.Y>FScroll.ClientHeight then Inc(Y,18);
      SetPreviewScroll(FScroll,X,Y); Y:=FScroll.VertScrollBar.Position;
      P:=P+Point(X,Y); Index:=BlockAt(P,Part); if Index<0 then Exit;
      FApplyingSelection:=True;
      try
        { GTK may still report an earlier widget allocation after scrolling.
          The document layout owns the paragraph's position. }
        Editor:=ParagraphEditor(Index);
        P:=P-EditorOrigin(Index,Part); Offset:=Editor.HitOffset(P.X,P.Y);
      finally FApplyingSelection:=False; end;
      SetSourceSelection(FSelectionAnchor,BlockOffset(Index)+Offset,False);
    end;
    2:begin
      if not FSelecting then Exit; FSelecting:=False; GetSourceSelection(Anchor,Focus);
      SetSourceSelection(Anchor,Focus);
    end;
    3,4:begin
      if Sender<>VisualEditor then Exit;
      TMathEditor(Sender).GetSourceSelection(Anchor,Focus); Index:=EditorIndex(Sender);
      if (Phase=3) and (ssShift in Shift) and (FSelectionAnchor>=0) then Anchor:=FSelectionAnchor
      else Anchor:=BlockOffset(Index)+Anchor;
      SetSourceSelection(Anchor,BlockOffset(Index)+Focus,False);
    end;
  end;
  SetPreviewScroll(FScroll,X,Y);
end;
procedure TPagedEditor.ReplaceSource(const Value:string; Anchor,Focus:Integer);
begin
  if FReadOnly or (Value=Source) then Exit;
  RememberEdit;
  FContextDue:=0; FReblockDue:=0; FDocument.ParseFile(Value); ResetBlocks(Focus); SetSourceSelection(Anchor,Focus);
  if Assigned(FOnChange) then FOnChange(Self);
end;
procedure TPagedEditor.ReplaceSelection(const Value:string);
var A,B,T:Integer; ContentText:string;
begin
  GetSourceSelection(A,B); if A>B then begin T:=A; A:=B; B:=T; end;
  ContentText:=Source; ReplaceSource(ReplaceSourceRange(ContentText,A,B,Value),A+Length(Value),A+Length(Value));
end;
procedure TPagedEditor.DocumentText(Sender:TObject; const Value:string; var Handled:Boolean);
begin
  if not CrossSelection then Exit; Handled:=True;
  FHandlingInput:=True;
  try ReplaceSelection(StringReplace(Value,'%','\%',[rfReplaceAll]));
  finally FHandlingInput:=False; end;
end;
procedure TPagedEditor.DocumentKey(Sender:TObject; Key:Word; Shift:TShiftState; var Handled:Boolean);
var A,B,AO,BO,I,T,L,R:Integer; ContentText,ClipboardText:string; Tree:TMathNode;
begin
  if FApplyingSelection or FReadOnly then Exit;
  FHandlingInput:=True;
  try
  if (ssCtrl in Shift) and (Key in [VK_HOME,VK_END]) then begin
    GetSourceSelection(A,B); B:=FDocument.BodyCaretLimit(Key=VK_END);
    RevealOffset(B);
    if ssShift in Shift then SetSourceSelection(A,B);
    Handled:=True; Exit;
  end;
  if (ssCtrl in Shift) and (Key=VK_A) then begin
    SetSourceSelection(Length(FDocument.Preamble),BodyEnd); Handled:=True; Exit;
  end;
  if not CrossSelection then Exit;
  GetSourceSelection(A,B); if A>B then begin T:=A; A:=B; B:=T; end;
  if (ssCtrl in Shift) and (Key in [VK_C,VK_X]) then begin
    LocateOffset(A,I,AO); LocateOffset(B,T,BO); ContentText:=''; ClipboardText:='';
    while I<=T do begin
      L:=Max(0,A-BlockOffset(I)); R:=Min(Length(FDocument.Blocks[I]),B-BlockOffset(I));
      Tree:=ParseParagraph(FDocument.Blocks[I],nil);
      try ContentText:=ContentText+ProseFragment(Tree,FDocument.Blocks[I],L,R);
        ClipboardText:=ClipboardText+BodyClipboardFragment(Tree,FDocument.Blocks[I],L,R);
      finally Tree.Free; end;
      Inc(I);
    end;
    WriteVisualClipboard(ContentText,ClipboardText); if Key=VK_X then ReplaceSelection(''); Handled:=True;
  end else if (ssCtrl in Shift) and (Key=VK_V) then begin
    Handled:=True; ClipboardText:=ReadBodyClipboard;
    if ClipboardText<>'' then ReplaceSelection(ClipboardText);
  end
  else if (Shift=[]) and (Key in [VK_BACK,VK_DELETE,VK_RETURN]) then begin
    if Key=VK_RETURN then ReplaceSelection(LineEnding+LineEnding) else ReplaceSelection(''); Handled:=True;
  end else if (Shift-[ssCtrl]=[]) and (Key in [VK_LEFT,VK_RIGHT]) then begin
    if Key=VK_LEFT then SetSourceSelection(A,A) else SetSourceSelection(B,B); Handled:=True;
  end;
  finally FHandlingInput:=False; end;
end;
procedure TPagedEditor.RevealOffset(Offset:Integer);
var Index,Local:Integer; P:TPoint;
begin
  LocateOffset(Offset,Index,Local); if Index<0 then Exit;
  ActivateBlock(Index,Local); P:=CaretPosition(Index);
  SetPreviewScroll(FScroll,FScroll.HorzScrollBar.Position,Max(0,P.Y-FScroll.ClientHeight div 3));
end;
procedure TPagedEditor.RevealPage(Number:Integer);
begin
  if (Number<1) or (Number>Length(FPages)) then Exit;
  SetPreviewScroll(FScroll,FScroll.HorzScrollBar.Position,FPageStyles[Number-1].Bounds.Top);
end;
function TPagedEditor.ViewOffset:Integer;
var P:TPoint; Index,Part:Integer;
begin
  Result:=SourceOffset; if FBlock>=0 then begin
    P:=CaretPosition(FBlock);
    if (P.Y>=FScroll.VertScrollBar.Position) and (P.Y<FScroll.VertScrollBar.Position+FScroll.ClientHeight) then Exit;
  end;
  Index:=BlockAt(Point(FTextBounds[pkBody].Left,FScroll.VertScrollBar.Position+16),Part);
  if Index>=0 then Result:=BlockOffset(Index);
end;
