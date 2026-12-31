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
  TPageFlex=record Stretch,Shrink:Word; end;
  TPageLine=record
    Top,Bottom,SourceOffset,EditorSpace:Integer;
    { InkOffset is relative to Top. A zero ascent marks unmeasured ink. }
    BreakPenalty,InkOffset:SmallInt;
    Ascent,Slide:Word;
    BoundaryOnly,KeepWithNext:Boolean;
    procedure MeasureInk(InkTop,Baseline:Integer);
    function PageBottom(MaxDepth:Integer):Integer; inline;
    procedure AddFlex(const Amount:TPageFlex);
    case Flexible:Boolean of
      False:(RepeatHead,RepeatFoot:Word);
      True:(Flex:TPageFlex);
  end;
  TPageLines=array of TPageLine;
  TPageShifts=array of Integer;
const
  PageEjectPenalty=-10000;
  PageClearPenalty=-10001;
procedure ScalePageLines(var Lines:TPageLines; Factor:Double);
function PaginateLines(const Lines:TPageLines; Height,FirstRoom,BodyHeight,Gap:Integer;
  out Shifts:TPageShifts; const Spaces:TPageLineSpaces; const TrailingSpace:TPageSpace; TopSkip:Integer=0):Integer; overload;
function PaginateLines(const Lines:TPageLines; Height,FirstRoom,BodyHeight,Gap:Integer;
  out Shifts:TPageShifts; TopSkip:Integer=0):Integer; overload;
function SamePageShifts(const A,B:TPageShifts):Boolean;
function PageSpaceBefore(const Spaces:TPageLineSpaces; Line:Integer):TPageSpace;
function PageLineInset(const Line:TPageLine; const Space:TPageSpace; Origin,TopSkip:Integer; First,AtTop:Boolean):Integer;
function PlacePageSlice(const Lines:TPageLines; var Shifts:TPageShifts; Shift,First,Room,BodyHeight:Integer;
  CanDefer:Boolean;
  FollowingHeight:Integer=0; MaxDepth:Integer=0):Integer;
function SplitColumns(const Lines:TPageLines; First,Count,Height,TopSkip,MaxDepth:Integer;
  Balance:Boolean; var Shifts,Ends:TPageShifts):Integer;
implementation
uses Math,TeXLineBreak;
function TPageLine.PageBottom(MaxDepth:Integer):Integer;
begin
  { TeX carries the last box depth separately until the next item. }
  Result:=Bottom;
  if Ascent>0 then Result:=Max(Result-MaxDepth,Min(Result,Int64(Top)+InkOffset+Ascent));
end;
procedure TPageLine.AddFlex(const Amount:TPageFlex);
begin
  Flexible:=True;
  Flex.Stretch:=Min(High(Word),Flex.Stretch+Amount.Stretch);
  Flex.Shrink:=Min(High(Word),Flex.Shrink+Amount.Shrink);
end;
procedure ScalePageLines(var Lines:TPageLines; Factor:Double);
var I:Integer;
begin
  if Factor=1 then Exit;
  Lines:=Copy(Lines);
  for I:=0 to High(Lines) do with Lines[I] do begin
    Top:=Round(Top*Factor); Bottom:=Round(Bottom*Factor);
    EditorSpace:=Round(EditorSpace*Factor);
    if Flexible then begin
      Flex.Stretch:=Min(High(Word),Round(Flex.Stretch*Factor));
      Flex.Shrink:=Min(High(Word),Round(Flex.Shrink*Factor));
    end else begin
      RepeatHead:=Min(High(Word),Round(RepeatHead*Factor));
      RepeatFoot:=Min(High(Word),Round(RepeatFoot*Factor));
    end;
    InkOffset:=EnsureRange(Round(InkOffset*Factor),Low(SmallInt),High(SmallInt));
    if Ascent<>0 then Ascent:=EnsureRange(Round(Ascent*Factor),1,High(Word));
  end;
end;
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
  if not Line.Flexible and (Line.RepeatHead>0) then Inc(Result,Line.RepeatHead)
  else if AtTop and (Line.Ascent>0) then begin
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
function PlacePageSlice(const Lines:TPageLines; var Shifts:TPageShifts; Shift,First,Room,BodyHeight:Integer;
  CanDefer:Boolean;
  FollowingHeight,MaxDepth:Integer):Integer;
var I,Legal,BestPenalty,Penalty,Stretch,Shrink,Used,Compression,Cost,BestCost:Integer;
    Bottom,Over:Int64; HasFlex:Boolean;
  function Excess(const Line:TPageLine):Int64; inline;
  begin
    Result:=Line.PageBottom(MaxDepth)-Bottom;
  end;
  function FindBreak:Integer;
  begin
    I:=First; Legal:=First; BestPenalty:=10000; BestCost:=MaxInt;
    Stretch:=0; Shrink:=0; HasFlex:=False;
    while I<Length(Lines) do begin
      if Lines[I].Flexible then begin
        HasFlex:=True;
        if I>First then begin
          Inc(Stretch,Lines[I].Flex.Stretch); Inc(Shrink,Lines[I].Flex.Shrink);
        end;
      end;
      Over:=Excess(Lines[I]); if Over>Shrink then Break;
      Inc(I); Penalty:=Lines[I-1].BreakPenalty;
      if Penalty<=PageEjectPenalty then Exit(I);
      if (I=Length(Lines)) and (FollowingHeight>0) and
         (Int64(Lines[I-1].Bottom)+FollowingHeight>Bottom+Shrink) then begin Dec(I); Break; end;
      if Lines[I-1].KeepWithNext or (Penalty>=10000) then Continue;
      if not Lines[I-1].Flexible then Inc(Over,Lines[I-1].RepeatFoot);
      if Over>Shrink then Continue;
      if HasFlex then begin
        if Over>0 then Cost:=TeXBadness(Over,Shrink) else Cost:=TeXBadness(-Over,Stretch);
        { Infinite badness discards a finite penalty. A tie favors the
          later row, as in TeX's page builder. }
        if Cost>=10000 then Cost:=100000 else Inc(Cost,Penalty);
        if (Cost>BestCost) or ((Legal>First) and (BestPenalty<=0) and (Penalty>0)) then Continue;
        BestCost:=Cost;
      end else if Penalty>BestPenalty then Continue;
      Legal:=I; BestPenalty:=Penalty;
    end;
    if I=Length(Lines) then Exit(I);
    if CanDefer and ((Legal=First) or ((BestPenalty>0) and
       ((I=First+1) or (Lines[High(Lines)].Bottom-Lines[First].Top<=BodyHeight)))) then Exit(First);
    if Legal>First then Exit(Legal);
    { An unbreakable group larger than the page still has to make progress. }
    Result:=Max(First+1,I);
  end;
begin
  Bottom:=Int64(Lines[First].Top)+Room;
  Result:=FindBreak;
  if Result<=First then Exit;
  Compression:=0;
  if Shrink>0 then begin
    Shrink:=0;
    for I:=First+1 to Result-1 do if Lines[I].Flexible then Inc(Shrink,Lines[I].Flex.Shrink);
    Compression:=EnsureRange(Excess(Lines[Result-1]),0,Shrink);
  end;
  Used:=0;
  for I:=First to Result-1 do begin
    Shifts[I]:=Shift;
    if Compression>0 then begin
      if (I>First) and Lines[I].Flexible then Inc(Used,Lines[I].Flex.Shrink);
      Dec(Shifts[I],Round(Compression*(Used/Shrink)));
    end;
  end;
end;
function SplitColumns(const Lines:TPageLines; First,Count,Height,TopSkip,MaxDepth:Integer;
  Balance:Boolean; var Shifts,Ends:TPageShifts):Integer;
var Lo,Hi,Mid:Integer;
  function Split(Target:Integer):Integer;
  var I,Offset:Integer;
  begin
    Result:=First;
    for I:=0 to High(Ends) do begin
      if Result<Length(Lines) then begin
        with Lines[Result] do Offset:=Max(0,TopSkip-Ascent)-InkOffset;
        Result:=PlacePageSlice(Lines,Shifts,Offset-Lines[Result].Top,Result,
          Target-Offset,Height,False,0,MaxDepth);
      end;
      Ends[I]:=Result;
    end;
  end;
begin
  SetLength(Shifts,Length(Lines)); SetLength(Ends,EnsureRange(Count,1,20));
  Result:=Split(Height);
  if not Balance or (Result<Length(Lines)) or (First>=Result) then Exit;
  { Balance the last group at legal vertical breaks, keeping explicit
    column breaks and the same penalties and display glue as page view. }
  Lo:=Max(1,TopSkip); Hi:=Height;
  while Lo<Hi do begin
    Mid:=Lo+(Hi-Lo) div 2;
    if Split(Mid)<Length(Lines) then Lo:=Mid+1 else Hi:=Mid;
  end;
  Result:=Split(Hi);
end;
function PaginateLines(const Lines:TPageLines; Height,FirstRoom,BodyHeight,Gap:Integer;
  out Shifts:TPageShifts; const Spaces:TPageLineSpaces; const TrailingSpace:TPageSpace; TopSkip:Integer):Integer;
var Shift,Boundary,Start,Limit,First,Origin,Y,Cursor:Integer; HasContent:Boolean;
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
    Limit:=PlacePageSlice(Lines,Shifts,Shift,Start,Boundary-Y,BodyHeight,HasContent);
    if Limit=Length(Lines) then begin
      Shift:=Shifts[Limit-1]; HasContent:=True;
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
