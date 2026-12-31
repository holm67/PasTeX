{ SPDX-License-Identifier: GPL-3.0-or-later }
procedure TColumnView.Paint;
begin
  if (Editor<>nil) and (Editor.Host<>nil) then Editor.PaintContinuation(Canvas,Offset);
end;
procedure TColumnView.MouseDown(Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
begin
  if Button=mbLeft then MouseCapture:=True;
  Editor.MouseDown(Button,Shift,X+Offset.X,Y+Offset.Y);
  if not Editor.MouseSelecting and MouseCapture then MouseCapture:=False;
end;
procedure TColumnView.MouseUp(Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
begin Editor.MouseUp(Button,Shift,X+Offset.X,Y+Offset.Y); end;
procedure TColumnView.MouseMove(Shift:TShiftState; X,Y:Integer);
begin
  Editor.MouseMove(Shift,X+Offset.X,Y+Offset.Y); Cursor:=Editor.Cursor;
end;
procedure TColumnView.MouseLeave;
begin inherited; if Editor.Host<>nil then Editor.Perform(CM_MOUSELEAVE,0,0); end;
procedure TColumnView.DblClick;
begin Editor.DblClick; end;
function TColumnView.DoMouseWheel(Shift:TShiftState; WheelDelta:Integer; MousePos:TPoint):Boolean;
begin Result:=Editor.DoMouseWheel(Shift,WheelDelta,MousePos); end;
procedure TColumnView.DoContextPopup(MousePos:TPoint; var Handled:Boolean);
begin Editor.DoContextPopup(MousePos+Offset,Handled); end;

function TPageText.GetMouseCapture:Boolean;
var Capture:TControl;
begin
  Result:=inherited GetMouseCapture;
  if Result or (FContinuations=nil) then Exit;
  Capture:=GetCaptureControl;
  Result:=(Capture is TColumnView) and (TColumnView(Capture).Editor=Self);
end;

procedure TPageText.HideContinuations;
var Panel:TPreviewPanel;
begin
  for Panel in FContinuations do if Panel<>nil then Panel.Visible:=False;
end;
procedure TPageText.Invalidate;
var Panel:TPreviewPanel;
begin
  inherited;
  if (Host=nil) or (csDestroying in ComponentState) then Exit;
  for Panel in FContinuations do if (Panel<>nil) and Panel.Visible then Panel.Invalidate;
end;

procedure TPagedEditor.ClipToColumn(var Bounds:TRect; RightSide:Boolean);
var Edge:Integer;
begin
  Edge:=FTextBounds[pkBody].CenterPoint.X-FColumnRule div 2;
  if RightSide then Bounds.Left:=Max(Bounds.Left,Edge+FColumnRule)
  else Bounds.Right:=Min(Bounds.Right,Edge);
end;

function TPagedEditor.ColumnBounds(Index,Part:Integer):TRect;
begin
  with FBlocks[Index] do begin
    Result:=FTextBounds[Flow.Kind];
    if Length(Parts)=0 then begin
      Result.Top:=Flow.Top; Result.Bottom:=Result.Top+Flow.Height;
    end else begin
      if Parts[Part].Right then OffsetRect(Result,FTextBounds[pkBody].Width-Result.Width,0);
      Result.Top:=Parts[Part].Top; Result.Bottom:=Result.Top+Parts[Part].Height;
    end;
  end;
end;

function TPagedEditor.EditorOrigin(Index,Part:Integer):TPoint;
begin
  with FBlocks[Index] do begin
    Result:=ColumnBounds(Index,Part).TopLeft;
    Dec(Result.X,Editor.MarginLeft);
    if Part>0 then Dec(Result.Y,Parts[Part].Offset);
  end;
end;
function TPagedEditor.CaretPosition(Index:Integer):TPoint;
var I:Integer;
begin
  with FBlocks[Index] do begin
    Result:=Editor.CaretPoint; I:=High(Parts);
    while (I>0) and (Result.Y<Parts[I].Offset) do Dec(I);
    Result:=Result+EditorOrigin(Index,Max(0,I));
  end;
end;

procedure TPagedEditor.FitContinuations(Index:Integer);
var I,J,First,Last:Integer; Pane:TColumnView; R:TRect; Origin:TPoint; Live:TPageText;
begin
  Live:=FBlocks[Index].Editor;
  First:=FScroll.VertScrollBar.Position-FScroll.ClientHeight;
  Last:=First+3*FScroll.ClientHeight;
  J:=0;
  with FBlocks[Index] do
    for I:=1 to High(Parts) do begin
      R:=ColumnBounds(Index,I);
      if (R.Bottom<First) or (R.Top>Last) then Continue;
      if J>=Length(Live.FContinuations) then begin
        SetLength(Live.FContinuations,J+1);
        Pane:=TColumnView.Create(Live); Live.FContinuations[J]:=Pane;
        Pane.Visible:=False; Pane.Editor:=Live; Pane.PopupMenu:=PopupMenu;
        Pane.BevelOuter:=bvNone; Pane.Parent:=FScroll;
      end else Pane:=TColumnView(Live.FContinuations[J]);
      Origin:=EditorOrigin(Index,I); R.Left:=Origin.X; R.Right:=R.Left+Live.Width;
      ClipToColumn(R,Parts[I].Right);
      Pane.Offset:=R.TopLeft-Origin;
      Pane.SetDocumentBounds(R.Left,R.Top,R.Width,R.Height);
      if not Pane.Visible then Pane.Visible:=True;
      Inc(J);
    end;
  for I:=J to High(Live.FContinuations) do Live.FContinuations[I].Visible:=False;
end;

procedure TPagedEditor.FitEditor(Index:Integer);
var Live:TPageText; H,W,X:Integer; R:TRect;
begin
  if (Index<0) or (Index>High(FBlocks)) then Exit;
  with FBlocks[Index] do begin
    Live:=Editor; if Live=nil then Exit;
    H:=Max(Flow.Height,Live.PreferredHeight); W:=Live.PreferredWidth;
    X:=EditorOrigin(Index,0).X; R:=Rect(X,Flow.Top,X+W,Flow.Top+H);
    if Flow.Kind=pkColumn then begin
      ClipToColumn(R,(Length(Parts)>0) and Parts[0].Right);
      if Length(Parts)>1 then R.Bottom:=R.Top+Parts[0].Height;
    end;
    Panel.SetDocumentBounds(R.Left,R.Top,R.Width,R.Height);
    Live.SetBounds(X-R.Left,0,W,R.Height);
    if (Length(Parts)>1) or (Live.FContinuations<>nil) then FitContinuations(Index);
  end;
end;
