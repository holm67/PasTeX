unit PageExpansion;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses NativePagination, NativeFloats;
type
  TExpandedPageLines=array of TPageLines;
  TPageGap=record Position,Height,Page:Integer; end;
  TPageGaps=array of TPageGap;
  TPagePart=record
    Top,Offset,Height:Integer;
    Right:Boolean;
  end;
  TPageParts=array of TPagePart;
  TColumnProjection=record
    Starts,ToSheet:TPageShifts;
  end;
procedure ProjectColumns(const Slots:TPageSlots; const SheetTops,SlotTops:TPageShifts;
  var PageExtra:TPageShifts; out Projection:TColumnProjection);
procedure ProjectParagraph(var Block:TPageBlock; First,Last:Integer; const Slots:TPageSlots;
  const Projection:TColumnProjection; out Parts:TPageParts);
{ Add editor-only space without changing the collapsed document's page breaks. }
procedure ExpandPageSources(var Blocks:TPageBlocks; const Expanded:TExpandedPageLines;
  const SheetTops:array of Integer; out PageExtra:TPageShifts);
procedure InsertPageGaps(var Blocks:TPageBlocks; var Gaps:TPageGaps; var PageExtra:TPageShifts);
implementation
uses Math;
procedure ProjectColumns(const Slots:TPageSlots; const SheetTops,SlotTops:TPageShifts;
  var PageExtra:TPageShifts; out Projection:TColumnProjection);
var I,J,Added:Integer; SlotExtra:TPageShifts;
begin
  Projection:=Default(TColumnProjection);
  if Length(Slots)=High(SheetTops) then Exit;
  SlotExtra:=PageExtra; PageExtra:=nil; SetLength(PageExtra,High(SheetTops));
  SetLength(Projection.Starts,Length(Slots)); SetLength(Projection.ToSheet,Length(Slots));
  Added:=0;
  for I:=0 to High(Slots) do begin
    J:=Slots[I].Sheet;
    Projection.Starts[I]:=SlotTops[I]+Added; Inc(Added,SlotExtra[I]);
    PageExtra[J]:=Max(PageExtra[J],SlotExtra[I]);
  end;
  Added:=0;
  for I:=0 to High(Slots) do begin
    J:=Slots[I].Sheet;
    if (I>0) and not Slots[I].Right then Inc(Added,PageExtra[J-1]);
    Projection.ToSheet[I]:=SheetTops[J]+Added-Projection.Starts[I];
  end;
end;

procedure ProjectParagraph(var Block:TPageBlock; First,Last:Integer; const Slots:TPageSlots;
  const Projection:TColumnProjection; out Parts:TPageParts);
var I,J,N,Start,Finish,Mid:Integer;
begin
  Parts:=nil;
  First:=EnsureRange(First,0,High(Slots)); Last:=EnsureRange(Last,First,High(Slots));
  if (Block.Kind=pkColumn) and ((First<>Last) or Slots[First].Right) then begin
    SetLength(Parts,Last-First+1); J:=First; N:=0;
    Parts[0].Right:=Slots[J].Right; Parts[0].Top:=Block.Top+Projection.ToSheet[J];
    Finish:=0;
    if Last>First then for I:=0 to High(Block.Lines) do begin
      with Block.Lines[I] do begin
        Start:=Top+Block.Shifts[I];
        Mid:=Block.Top+Start+(Bottom-Top) div 2;
        if (J<Last) and (Mid>=Projection.Starts[J+1]) then begin
          { Every continuation shares the same draft, selection and history.
            Cut only the visible strip at the natural line boundary. }
          Parts[N].Height:=Max(1,Finish-Parts[N].Offset);
          repeat Inc(J) until (J=Last) or (Mid<Projection.Starts[J+1]);
          Inc(N); Parts[N].Right:=Slots[J].Right;
          Parts[N].Offset:=Max(0,Start);
          if not Flexible then Dec(Parts[N].Offset,Min(Parts[N].Offset,Integer(RepeatHead)));
          Parts[N].Top:=Block.Top+Parts[N].Offset+Projection.ToSheet[J];
        end;
        Finish:=Bottom+Block.Shifts[I]+EditorSpace;
        if not Flexible then Inc(Finish,RepeatFoot);
      end;
    end;
    Parts[N].Height:=Max(1,Block.Height-Parts[N].Offset);
    SetLength(Parts,N+1);
  end;
  Inc(Block.Top,Projection.ToSheet[First]);
end;
procedure InsertPageGaps(var Blocks:TPageBlocks; var Gaps:TPageGaps; var PageExtra:TPageShifts);
var Order,Totals:TPageShifts; Original:TPageGaps; I,J,K,Before,After,Y:Integer; Base:TPageBlock;
  function ShiftAt(Position:Integer):Integer;
  var L,R,M:Integer;
  begin
    L:=0; R:=Length(Order);
    while L<R do begin M:=(L+R) div 2; if Original[Order[M]].Position<=Position then L:=M+1 else R:=M; end;
    Result:=0; if L>0 then Result:=Totals[L-1];
  end;
begin
  if Length(Gaps)=0 then Exit;
  Original:=Copy(Gaps); SetLength(Order,Length(Gaps)); SetLength(Totals,Length(Gaps));
  for I:=0 to High(Order) do begin
    J:=I;
    while (J>0) and (Original[Order[J-1]].Position>Original[I].Position) do begin Order[J]:=Order[J-1]; Dec(J); end;
    Order[J]:=I;
  end;
  Before:=0;
  for I:=0 to High(Order) do begin
    K:=Order[I]; Inc(Gaps[K].Position,Before); Inc(Before,Gaps[K].Height); Totals[I]:=Before;
    if (Gaps[K].Page>=0) and (Gaps[K].Page<Length(PageExtra)) then Inc(PageExtra[Gaps[K].Page],Gaps[K].Height);
  end;
  for I:=0 to High(Blocks) do begin
    Base:=Blocks[I]; Before:=ShiftAt(Base.Top); After:=ShiftAt(Base.Top+Base.Height-1);
    Inc(Blocks[I].Top,Before); Inc(Blocks[I].Height,After-Before);
    Blocks[I].Shifts:=Copy(Base.Shifts);
    for J:=0 to High(Base.Lines) do begin
      Y:=Base.Top+Base.Lines[J].Top+Base.Shifts[J];
      Inc(Blocks[I].Shifts[J],ShiftAt(Y)-Before);
    end;
  end;
end;
procedure ExpandPageSources(var Blocks:TPageBlocks; const Expanded:TExpandedPageLines;
  const SheetTops:array of Integer; out PageExtra:TPageShifts);
type TBand=record Position,Height,Total,Block,Line:Integer; end;
     TMapping=record Line,First,Bottom,Added,Before:TPageShifts; end;
var Bands:array of TBand; Maps:array of TMapping; Band:TBand;
    I,J,K,N,Y,Top,Height,Extra,Before:Integer; Base:TPageBlock; SameLines,HasSpace:Boolean;
  function SheetAt(Position:Integer):Integer;
  var R,M:Integer;
  begin
    Result:=0; R:=High(SheetTops);
    while Result+1<R do begin
      M:=(Result+R) div 2;
      if SheetTops[M]<=Position then Result:=M else R:=M;
    end;
  end;
  function LinePosition(Index:Integer):Integer; inline;
  begin
    { Adjacent ink rectangles can overlap. Compare line centres, breaking
      ties in source order for commands with zero printed height. }
    with Base.Lines[Index] do
      Result:=Base.Top+Base.Shifts[Index]+Top+(Bottom-Top) div 2;
  end;
  function ShiftAt(Position,Index:Integer):Integer;
  var L,R,K:Integer;
  begin
    L:=0; R:=Length(Bands);
    while L<R do begin
      K:=(L+R) div 2;
      if (Bands[K].Position<Position) or ((Bands[K].Position=Position) and
         ((Bands[K].Block<I) or ((Bands[K].Block=I) and (Bands[K].Line<Index)))) then L:=K+1 else R:=K;
    end;
    Result:=0; if L>0 then Result:=Bands[L-1].Total;
  end;
begin
  PageExtra:=nil; SetLength(PageExtra,Max(0,High(SheetTops))); Bands:=nil; Maps:=nil;
  for I:=0 to Min(High(Blocks),High(Expanded)) do begin
    if (Length(Expanded[I])=0) or (Length(Blocks[I].Lines)=0) then Continue;
    Base:=Blocks[I]; SameLines:=Length(Expanded[I])=Length(Base.Lines); HasSpace:=False;
    if SameLines then for J:=0 to High(Base.Lines) do begin
      if (Expanded[I][J].Top<>Base.Lines[J].Top) or (Expanded[I][J].Bottom<>Base.Lines[J].Bottom) or
        (Expanded[I][J].SourceOffset<>Base.Lines[J].SourceOffset) then begin SameLines:=False; Break; end;
      HasSpace:=HasSpace or (Expanded[I][J].EditorSpace<>0) or (Base.Lines[J].EditorSpace<>0);
    end;
    { Most paragraphs reuse their collapsed lines. Only expanded source and
      annotations need a mapping; untouched blocks use the final shift pass. }
    if SameLines and not HasSpace then Continue;
    if Length(Maps)=0 then SetLength(Maps,Length(Blocks));
    SetLength(Maps[I].Line,Length(Expanded[I])); SetLength(Maps[I].Before,Length(Expanded[I]));
    SetLength(Maps[I].Added,Length(Base.Lines)); SetLength(Maps[I].First,Length(Base.Lines));
    SetLength(Maps[I].Bottom,Length(Base.Lines));
    for J:=0 to High(Base.Lines) do Maps[I].First[J]:=MaxInt;
    K:=0;
    for J:=0 to High(Expanded[I]) do begin
      if SameLines then K:=J
      else if Expanded[I][J].Slide>0 then begin
        while (K<High(Base.Lines)) and (Base.Lines[K].Slide<Expanded[I][J].Slide) do Inc(K);
      end else
        while (K<High(Base.Lines)) and (Base.Lines[K+1].SourceOffset<=Expanded[I][J].SourceOffset) do Inc(K);
      Maps[I].Line[J]:=K; Maps[I].First[K]:=Min(Maps[I].First[K],Expanded[I][J].Top);
      Maps[I].Bottom[K]:=Max(Maps[I].Bottom[K],Expanded[I][J].Bottom);
      Maps[I].Before[J]:=Maps[I].Added[K]; Inc(Maps[I].Added[K],Expanded[I][J].EditorSpace);
    end;
    for J:=0 to High(Base.Lines) do if Maps[I].First[J]<>MaxInt then begin
      Extra:=Max(0,Maps[I].Bottom[J]-Maps[I].First[J]-(Base.Lines[J].Bottom-Base.Lines[J].Top))+Maps[I].Added[J];
      if Extra=0 then Continue;
      Y:=LinePosition(J); N:=Length(Bands); SetLength(Bands,N+1);
      Bands[N].Position:=Y; Bands[N].Height:=Extra; Bands[N].Block:=I; Bands[N].Line:=J;
      if Length(PageExtra)>0 then Inc(PageExtra[SheetAt(Y)],Extra);
    end;
  end;
  if Length(Bands)=0 then Exit;
  for I:=1 to High(Bands) do begin
    Band:=Bands[I]; J:=I;
    while (J>0) and (Bands[J-1].Position>Band.Position) do begin Bands[J]:=Bands[J-1]; Dec(J); end;
    Bands[J]:=Band;
  end;
  Extra:=0;
  for I:=0 to High(Bands) do begin Inc(Extra,Bands[I].Height); Bands[I].Total:=Extra; end;
  for I:=0 to High(Blocks) do begin
    Base:=Blocks[I]; Before:=ShiftAt(Base.Top,0); Top:=Base.Top+Before;
    Height:=Base.Height+ShiftAt(Base.Top+Base.Height,MaxInt)-Before;
    Blocks[I].Top:=Top;
    if (I<=High(Expanded)) and (Length(Maps[I].Line)>0) then begin
      Blocks[I].Lines:=Expanded[I]; Blocks[I].Shifts:=nil; SetLength(Blocks[I].Shifts,Length(Expanded[I]));
      for J:=0 to High(Expanded[I]) do begin
        K:=Maps[I].Line[J]; Y:=Base.Top+Base.Lines[K].Top+Base.Shifts[K];
        Blocks[I].Shifts[J]:=Y+ShiftAt(LinePosition(K),K)-Top-Maps[I].First[K]+Maps[I].Before[J];
      end;
    end else begin
      Blocks[I].Shifts:=Copy(Base.Shifts);
      for J:=0 to High(Base.Lines) do
        Inc(Blocks[I].Shifts[J],ShiftAt(LinePosition(J),J)-Before);
    end;
    for J:=0 to High(Blocks[I].Lines) do Height:=Max(Height,Blocks[I].Lines[J].Bottom+Blocks[I].Shifts[J]+Blocks[I].Lines[J].EditorSpace+2);
    Blocks[I].Height:=Height;
  end;
end;
end.
