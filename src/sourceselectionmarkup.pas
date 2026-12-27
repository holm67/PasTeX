unit SourceSelectionMarkup;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, Types, Graphics, SynEdit, SynEditMarkup, SynEditMiscClasses, SourceRanges;
type
  TSourceSelectionMarkup=class(TSynEditMarkup)
  private
    FSpans:array of record First,Last:TPoint; end;
    function RowSpan(Index,Row:Integer; out L,R:Integer):Boolean;
  public
    procedure SetRanges(const Source:string; const Ranges:TSourceRanges);
    function GetMarkupAttributeAtRowCol(const Row:Integer; const Col:TLazSynDisplayTokenBound;
      const Rtl:TLazSynDisplayRtlInfo):TSynSelectedColor; override;
    procedure GetNextMarkupColAfterRowCol(const Row:Integer; const Col:TLazSynDisplayTokenBound;
      const Rtl:TLazSynDisplayRtlInfo; out NextPhys,NextLog:Integer); override;
  end;
function EditorPointOffset(Editor:TCustomSynEdit; const P:TPoint):Integer;
function EditorCaretOffset(Editor:TCustomSynEdit):Integer;
procedure EditorSelectionRange(Editor:TCustomSynEdit; out First,Last:Integer);
procedure ReadEditorSelection(Editor:TCustomSynEdit; out Anchor,Focus:Integer);
procedure SetEditorSelection(Editor:TSynEdit; const Source:string; Anchor,Focus:Integer);
procedure LoadEditorText(Editor:TSynEdit; const Source:string; ResetUndo:Boolean=False);
procedure ReplaceEditorText(Editor:TSynEdit; const Before,After:string; Anchor,Focus:Integer);
implementation
uses Math, SynEditTypes;
type TSourceBufferAccess=class(TSynEdit);
function PointOffset(Lines:TStrings; const P:TPoint; StartRow:Integer=1):Integer;
var I,Row,Eol:Integer;
begin
  Result:=0;
  if (P.Y<1) or (Lines.Count=0) then Exit;
  Row:=Min(P.Y,Lines.Count)-1; Eol:=Length(Lines.LineBreak);
  for I:=StartRow-1 to Row-1 do Inc(Result,Length(Lines[I])+Eol);
  if P.Y>Lines.Count then Inc(Result,Length(Lines[Row]))
  else Inc(Result,EnsureRange(P.X-1,0,Length(Lines[Row])));
end;
function EditorPointOffset(Editor:TCustomSynEdit; const P:TPoint):Integer;
begin Result:=PointOffset(Editor.Lines,P); end;
function EditorCaretOffset(Editor:TCustomSynEdit):Integer;
begin
  { TextBetweenPoints changes SynEdit's internal selection and repaints wrapped lines. }
  Result:=EditorPointOffset(Editor,Editor.LogicalCaretXY);
end;
procedure EditorSelectionRange(Editor:TCustomSynEdit; out First,Last:Integer);
var A:TPoint; Base:Integer;
begin
  if not Editor.SelAvail then begin First:=EditorCaretOffset(Editor); Last:=First; Exit; end;
  A:=Editor.BlockBegin; A.Y:=Max(1,A.Y);
  Base:=EditorPointOffset(Editor,Point(1,A.Y));
  First:=Base+PointOffset(Editor.Lines,A,A.Y);
  Last:=Max(First,Base+PointOffset(Editor.Lines,Editor.BlockEnd,A.Y));
end;
procedure ReadEditorSelection(Editor:TCustomSynEdit; out Anchor,Focus:Integer);
begin
  if Editor.SelAvail and (Editor.LogicalCaretXY=Editor.BlockBegin) then
    EditorSelectionRange(Editor,Focus,Anchor)
  else EditorSelectionRange(Editor,Anchor,Focus);
end;
procedure LoadEditorText(Editor:TSynEdit; const Source:string; ResetUndo:Boolean);
var Sep:string;
begin
  if not TSourceBufferAccess(Editor).TextBuffer.TrailingLineBreak and (Editor.Text=Source) then begin
    if ResetUndo then Editor.ClearUndo;
    Exit;
  end;
  Sep:=SourceLineBreak(Source);
  { Keep source positions independent of the host's line separator. Store a
    final newline as an editable empty line instead of an implicit suffix. }
  Editor.Lines.LineBreak:=Sep;
  with TSourceBufferAccess(Editor).TextBuffer do begin LineBreak:=Sep; TrailingLineBreak:=False; end;
  if (Source<>'') and (Source[Length(Source)]=#10) then Editor.Text:=Source+Sep
  else Editor.Text:=Source;
  Editor.ClearUndo;
end;
procedure ReplaceEditorText(Editor:TSynEdit; const Before,After:string; Anchor,Focus:Integer);
var First,OldEnd,NewEnd:Integer; A,B:TPoint;
begin
  SourceDifference(Before,After,First,OldEnd,NewEnd);
  Editor.BeginUndoBlock;
  try
    if (OldEnd<>First) or (NewEnd<>First) then begin
      A:=SourceBytePoint(Before,First); B:=AdvanceSourcePoint(Before,First,OldEnd,A);
      Editor.TextBetweenPointsEx[A,B,scamEnd]:=Copy(After,First+1,NewEnd-First);
    end;
    SetEditorSelection(Editor,After,Anchor,Focus);
  finally Editor.EndUndoBlock; end;
end;
procedure SetEditorSelection(Editor:TSynEdit; const Source:string; Anchor,Focus:Integer);
var First,Last:TPoint;
begin
  if Anchor<=Focus then begin
    First:=SourceBytePoint(Source,Anchor);
    Last:=AdvanceSourcePoint(Source,Anchor,Focus,First);
  end else begin
    Last:=SourceBytePoint(Source,Focus);
    First:=AdvanceSourcePoint(Source,Focus,Anchor,Last);
  end;
  Editor.BeginUpdate;
  try
    Editor.LogicalCaretXY:=Last;
    Editor.BlockBegin:=First; Editor.BlockEnd:=Last;
    Editor.LogicalCaretXY:=Last;
  finally Editor.EndUpdate; end;
end;
function TSourceSelectionMarkup.RowSpan(Index,Row:Integer; out L,R:Integer):Boolean;
begin
  with FSpans[Index] do begin
    Result:=(Row>=First.Y) and (Row<=Last.Y);
    if not Result then Exit;
    if Row=First.Y then L:=First.X else L:=1;
    if Row=Last.Y then R:=Last.X else R:=MaxInt;
  end;
end;
procedure TSourceSelectionMarkup.SetRanges(const Source:string; const Ranges:TSourceRanges);
var I,Position:Integer; PointNow:TPoint;
  function PositionAt(Offset:Integer):TPoint;
  begin
    PointNow:=AdvanceSourcePoint(Source,Position,Offset,PointNow);
    Position:=Offset; Result:=PointNow;
  end;
begin
  if (Length(Ranges)=0) and (Length(FSpans)=0) then Exit;
  SetLength(FSpans,Length(Ranges));
  Position:=0; PointNow:=Point(1,1);
  for I:=0 to High(Ranges) do begin FSpans[I].First:=PositionAt(Ranges[I].Start); FSpans[I].Last:=PositionAt(Ranges[I].Finish); end;
  MarkupInfo.Foreground:=clHighlightText; MarkupInfo.Background:=clHighlight;
  { Invalidate the viewport without passing an artificial end line through
    SynEdit's wrapped-line map. }
  TSynEdit(SynEdit).Invalidate;
end;
function TSourceSelectionMarkup.GetMarkupAttributeAtRowCol(const Row:Integer;
  const Col:TLazSynDisplayTokenBound; const Rtl:TLazSynDisplayRtlInfo):TSynSelectedColor;
var I,L,R:Integer;
begin
  Result:=nil;
  for I:=0 to High(FSpans) do begin
    if not RowSpan(I,Row,L,R) then Continue;
    if (Col.Logical>=L) and (Col.Logical<R) then Exit(TSynSelectedColor(MarkupInfo));
  end;
end;
procedure TSourceSelectionMarkup.GetNextMarkupColAfterRowCol(const Row:Integer;
  const Col:TLazSynDisplayTokenBound; const Rtl:TLazSynDisplayRtlInfo; out NextPhys,NextLog:Integer);
var I,L,R:Integer;
  procedure Include(Value:Integer);
  begin if (Value>Col.Logical) and ((NextLog<0) or (Value<NextLog)) then NextLog:=Value; end;
begin
  NextPhys:=-1; NextLog:=-1;
  for I:=0 to High(FSpans) do begin
    if not RowSpan(I,Row,L,R) then Continue;
    Include(L); if R<MaxInt then Include(R);
  end;
end;
end.
