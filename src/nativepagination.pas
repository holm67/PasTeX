unit NativePagination;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface
type
  TSourcePage=record Offset,Page:Integer; end;
  TSourcePages=array of TSourcePage;
  TPageTopSkipLookup=function(Offset:Integer):Double of object;
  TPageLineContribution=record First,After,SourceOffset:Integer; end;
  TPageLineContributions=array of TPageLineContribution;
  TPageSpace=record
    Natural,Discardable,ProtectedOffset:Integer;
    ProtectedSkip:Boolean;
    procedure Append(Pixels:Integer; Starred:Boolean; SourceOffset:Integer=0);
    function Advance(AtTop:Boolean; TopSkip:Integer=0):Integer;
  end;
  TPageLineSpace=record
    Index:Integer;
    Space:TPageSpace;
  end;
  TPageLineSpaces=array of TPageLineSpace;
  TPageLine=record
    Top,Bottom,SourceOffset,EditorSpace,Slide:Integer;
    { InkOffset is relative to Top. A zero ascent marks unmeasured ink. }
    BreakPenalty,InkOffset:SmallInt;
    Ascent:Word;
    BoundaryOnly,KeepWithNext:Boolean;
    procedure MeasureInk(InkTop,Baseline:Integer);
  end;
  TPageLines=array of TPageLine;
  TPageShifts=array of Integer;
const
  PageEjectPenalty=-10000;
  PageClearPenalty=-10001;
function PaginateLines(const Lines:TPageLines; Height,FirstRoom,BodyHeight,Gap:Integer;
  out Shifts:TPageShifts; const Spaces:TPageLineSpaces; const TrailingSpace:TPageSpace; TopSkip:Integer=0):Integer; overload;
function PaginateLines(const Lines:TPageLines; Height,FirstRoom,BodyHeight,Gap:Integer;
  out Shifts:TPageShifts; TopSkip:Integer=0):Integer; overload;
function SamePageShifts(const A,B:TPageShifts):Boolean;
function PageSpaceBefore(const Spaces:TPageLineSpaces; Line:Integer):TPageSpace;
function PageLineInset(const Line:TPageLine; const Space:TPageSpace; Origin,TopSkip:Integer; First,AtTop:Boolean):Integer;
function PageLineLimit(const Lines:TPageLines; First,Room,BodyHeight:Integer; CanDefer:Boolean;
  FollowingHeight:Integer=0):Integer;
implementation
uses Math;
procedure TPageSpace.Append(Pixels:Integer; Starred:Boolean; SourceOffset:Integer);
begin
  Inc(Natural,Pixels);
  if Starred and not ProtectedSkip then ProtectedOffset:=SourceOffset;
  ProtectedSkip:=ProtectedSkip or Starred;
  if not ProtectedSkip then Inc(Discardable,Pixels);
end;
function TPageSpace.Advance(AtTop:Boolean; TopSkip:Integer):Integer;
begin
  Result:=Natural;
  if AtTop then begin
    Dec(Result,Discardable);
    { The rule inserted by \vspace* is the first box on the page. }
    if ProtectedSkip then Inc(Result,Max(0,TopSkip));
  end;
end;
procedure TPageLine.MeasureInk(InkTop,Baseline:Integer);
begin
  Dec(InkTop,Top); Dec(Baseline,Top);
  if Ascent>0 then begin
    InkTop:=Min(InkTop,InkOffset); Baseline:=Max(Baseline,InkOffset+Ascent);
  end;
  InkOffset:=EnsureRange(InkTop,Low(SmallInt),High(SmallInt));
  Ascent:=EnsureRange(Baseline-InkOffset,1,High(Word));
end;
function PageSpaceBefore(const Spaces:TPageLineSpaces; Line:Integer):TPageSpace;
var Left,Right,Middle:Integer;
begin
  Left:=0; Right:=High(Spaces);
  while Left<=Right do begin
    Middle:=Left+(Right-Left) div 2;
    if Spaces[Middle].Index=Line then Exit(Spaces[Middle].Space);
    if Spaces[Middle].Index<Line then Left:=Middle+1 else Right:=Middle-1;
  end;
  Result:=Default(TPageSpace);
end;
function PageLineInset(const Line:TPageLine; const Space:TPageSpace; Origin,TopSkip:Integer; First,AtTop:Boolean):Integer;
begin
  Result:=Space.Advance(AtTop,TopSkip);
  if AtTop and (Line.Ascent>0) then begin
    { Start from the measured ink, after dropping preceding vertical glue. }
    Dec(Result,Line.InkOffset);
    if not Space.ProtectedSkip then Inc(Result,Max(0,TopSkip-Line.Ascent));
  end else if First then Inc(Result,Max(0,Line.Top-Origin-Space.Natural));
end;
function SamePageShifts(const A,B:TPageShifts):Boolean;
var I:Integer;
begin
  if Length(A)<>Length(B) then Exit(False);
  for I:=0 to High(A) do if A[I]<>B[I] then Exit(False);
  Result:=True;
end;
function PageLineLimit(const Lines:TPageLines; First,Room,BodyHeight:Integer; CanDefer:Boolean;
  FollowingHeight:Integer):Integer;
var I,Legal,BestPenalty,Penalty:Integer; Bottom:Int64;
begin
  I:=First; Legal:=First; BestPenalty:=10000;
  Bottom:=Int64(Lines[First].Top)+Room;
  while (I<Length(Lines)) and (Lines[I].Bottom<=Bottom) do begin
    Inc(I);
    Penalty:=Lines[I-1].BreakPenalty;
    if Penalty<=PageEjectPenalty then Exit(I);
    if (I=Length(Lines)) and (FollowingHeight>0) and
       (Int64(Lines[I-1].Bottom)+FollowingHeight>Bottom) then begin Dec(I); Break; end;
    if Lines[I-1].KeepWithNext then Continue;
    if (Penalty<10000) and (Penalty<=BestPenalty) then begin Legal:=I; BestPenalty:=Penalty; end;
  end;
  if I=Length(Lines) then Exit(I);
  { On a partially filled page, defer a short paragraph or an isolated
    first line when every fitting boundary carries a positive penalty. }
  if CanDefer and ((Legal=First) or ((BestPenalty>0) and
     ((I=First+1) or (Lines[High(Lines)].Bottom-Lines[First].Top<=BodyHeight)))) then Exit(First);
  if Legal>First then Exit(Legal);
  { An unbreakable group larger than the page still has to make progress. }
  Result:=Max(First+1,I);
end;
function PaginateLines(const Lines:TPageLines; Height,FirstRoom,BodyHeight,Gap:Integer;
  out Shifts:TPageShifts; const Spaces:TPageLineSpaces; const TrailingSpace:TPageSpace; TopSkip:Integer):Integer;
var I,Shift,Boundary,Start,Limit,First,Origin,Y,Cursor:Integer; HasContent:Boolean;
    Space:TPageSpace;
begin
  SetLength(Shifts,Length(Lines)); Boundary:=FirstRoom; Cursor:=0; First:=0; Origin:=0;
  if BodyHeight<=0 then Exit(Max(0,Height+TrailingSpace.Natural));
  HasContent:=FirstRoom<BodyHeight;
  if (Length(Lines)>0) and Lines[0].BoundaryOnly then begin
    Inc(First);
    Origin:=Lines[0].Top;
    Space:=PageSpaceBefore(Spaces,0); Cursor:=Space.Advance(not HasContent,TopSkip);
    HasContent:=HasContent or Space.ProtectedSkip;
    if (First<Length(Lines)) and HasContent and (Lines[0].BreakPenalty<=PageEjectPenalty) then begin
      Cursor:=Boundary+Gap; Inc(Boundary,Gap+BodyHeight); HasContent:=False;
    end;
    Shifts[0]:=Cursor-Origin;
  end;
  Shift:=0; Start:=First;
  while Start<Length(Lines) do begin
    Space:=PageSpaceBefore(Spaces,Start);
    Y:=Cursor+PageLineInset(Lines[Start],Space,Origin,TopSkip,Start=First,not HasContent);
    Shift:=Y-Lines[Start].Top;
    Limit:=PageLineLimit(Lines,Start,Boundary-Y,BodyHeight,HasContent);
    for I:=Start to Limit-1 do Shifts[I]:=Shift;
    if Limit=Length(Lines) then begin
      HasContent:=True;
      Break;
    end;
    Cursor:=Boundary+Gap; Inc(Boundary,Gap+BodyHeight);
    HasContent:=False; Start:=Limit;
  end;
  if First=Length(Lines) then Shift:=Cursor;
  Result:=Max(0,Height+Shift+TrailingSpace.Advance(not HasContent,TopSkip));
end;
function PaginateLines(const Lines:TPageLines; Height,FirstRoom,BodyHeight,Gap:Integer; out Shifts:TPageShifts; TopSkip:Integer):Integer;
begin
  Result:=PaginateLines(Lines,Height,FirstRoom,BodyHeight,Gap,Shifts,nil,Default(TPageSpace),TopSkip);
end;
end.
