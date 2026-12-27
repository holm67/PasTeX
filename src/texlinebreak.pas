unit TeXLineBreak;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses MathSpacing;
type
  TLineBreakPass=(bpAutomatic,bpPreliminary,bpHyphenated);
  TTeXInlineItem=record Width,Stretch,Shrink,BreakWidth:Double;
    Glue,BreakAfter,KeepGlue,ExplicitGlue,PenaltyNode,Flagged,Separate:Boolean;
    StretchOrder,ShrinkOrder:TGlueOrder; SplitAt:Word; Penalty:Integer; end;
  TTeXInlineItems=array of TTeXInlineItem;
  TTeXLine=record First,Finish,ContentFirst,ContentFinish:Integer;
    Ratio:Double; Hyphenated,Shrinking:Boolean; GlueOrder:TGlueOrder; end;
  TTeXLines=array of TTeXLine;
function ParagraphSkips(const Alignment:TParagraphAlignmentState; PointPixels:Double):TTeXParagraphSkips;
function GlueAdvance(const Glue:TTeXGlue; const Line:TTeXLine):Double;
function TeXBadness(Amount,Available:Double):Integer;
function BreakTeXLines(const Items:TTeXInlineItems; Width:Double):TTeXLines; overload;
function BreakTeXLines(const Items:TTeXInlineItems; Width:Double;
  const Skips:TTeXParagraphSkips; FirstLineExtra:Double=0;
  const Measures:TLineMeasures=nil; Penalties:PTeXPenalties=nil;
  Emergency:Double=0; Mode:TLineBreakPass=bpAutomatic):TTeXLines; overload;
implementation
uses Math;
function ParagraphSkips(const Alignment:TParagraphAlignmentState; PointPixels:Double):TTeXParagraphSkips;
var Kind:TParagraphSkip;
begin
  for Kind:=Low(TParagraphSkip) to High(TParagraphSkip) do
    Result[Kind]:=GlueInPixels(Alignment.Skips[Kind],PointPixels);
end;
function GlueAdvance(const Glue:TTeXGlue; const Line:TTeXLine):Double;
begin
  Result:=Glue.Width;
  if Line.Shrinking then begin
    if Line.GlueOrder=Glue.ShrinkOrder then Result:=Result+Line.Ratio*Glue.Shrink;
  end else if Line.GlueOrder=Glue.StretchOrder then Result:=Result+Line.Ratio*Glue.Stretch;
end;
function TeXBadness(Amount,Available:Double):Integer;
var T,S,R:Int64;
begin
  { TeX.web's badness routine uses scaled integers and bounds its cubic
    calculation. The ratio is unchanged when pixels replace TeX points. }
  if Amount<=0 then Exit(0); if Available<=0 then Exit(10000);
  T:=Round(Min(Amount,1E9)*65536); S:=Round(Min(Available,1E9)*65536);
  if T=0 then Exit(0); if S<=0 then Exit(10000);
  if T<=7230584 then R:=(T*297) div S
  else if S>=1663497 then R:=T div (S div 297)
  else R:=T;
  if R>1290 then Exit(10000);
  Result:=(R*R*R+131072) div 262144;
end;
function BreakTeXLines(const Items:TTeXInlineItems; Width:Double):TTeXLines;
begin
  Result:=BreakTeXLines(Items,Width,JustifiedParagraphSkips);
end;
function BreakTeXLines(const Items:TTeXInlineItems; Width:Double;
  const Skips:TTeXParagraphSkips; FirstLineExtra:Double;
  const Measures:TLineMeasures; Penalties:PTeXPenalties;
  Emergency:Double; Mode:TLineBreakPass):TTeXLines;
type TState=record Cost,Ratio:Double; Previous:Integer; Fit:Byte; GlueOrder:TGlueOrder; Shrinking:Boolean; end;
     TBreakGroup=record
       Cut,NextLine:Integer;
       States:array[0..3] of TState;
     end;
     TBackground=record Width:Double; Stretch,Shrink:array[TGlueOrder] of Double; Highest:TGlueOrder; end;
var Cuts:array of record Index,ContentFirst,ContentFinish,FirstGroup:Integer; end;
    Totals:array of Double; Stretch,Shrink:array[TGlueOrder] of array of Double;
    Groups:array of TBreakGroup; GroupAt:array of Integer;
    Source,Dest,Next,GroupCount,LastLine,BestGroup,GroupLimit,PreviousGroup:Integer;
    Candidate:^TState;
    I,J,K,C,F,PF,Start,Finish,Pass,Bad,Penalty,BestFit,N,LastContent,FirstActive,Lower:Integer;
    Order,MaxOrder,Level,Highest:TGlueOrder;
    Natural,Available,Delta,Ratio,Cost,Best,Largest,FirstWidth:Double;
    Line:TTeXLine; EndLine,Monotone,FinalPass,Artificial,HasStart:Boolean;
    FirstPass,LastPass,Threshold:Integer;
    Extra,Ceiling:Double;
    Background:array[Boolean] of TBackground;
    Margins:^TBackground;
  function AddGroup(Cut,NextLine:Integer):Integer;
  var Fit,Capacity:Integer;
  begin
    if GroupCount=Length(Groups) then begin
      Capacity:=Max(16,GroupCount*2);
      if GroupCount<C then Capacity:=Min(C,Capacity);
      SetLength(Groups,Capacity);
    end;
    Result:=GroupCount; Inc(GroupCount);
    Groups[Result].Cut:=Cut; Groups[Result].NextLine:=NextLine;
    for Fit:=0 to 3 do Groups[Result].States[Fit].Cost:=1E100;
  end;
  procedure TrimGroups(First:Integer);
  var A,B,Worst:Integer; WorstCost,NewCost:Double;
    function LeastCost(Index:Integer):Double;
    var Fit:Integer;
    begin
      Result:=Groups[Index].States[0].Cost;
      for Fit:=1 to 3 do if Groups[Index].States[Fit].Cost<Result then Result:=Groups[Index].States[Fit].Cost;
    end;
  begin
    { A very long ragged paragraph can reach each breakpoint on thousands
      of different line numbers. Limit alternate paths per breakpoint. }
    for A:=First to GroupCount-1 do GroupAt[Groups[A].NextLine]:=0;
    Worst:=-1; WorstCost:=0;
    for A:=First+GroupLimit to GroupCount-1 do begin
      if Worst<0 then begin
        Worst:=First; WorstCost:=LeastCost(First);
        for B:=First+1 to First+GroupLimit-1 do begin
          NewCost:=LeastCost(B);
          if NewCost>WorstCost then begin WorstCost:=NewCost; Worst:=B; end;
        end;
      end;
      if LeastCost(A)<WorstCost then begin Groups[Worst]:=Groups[A]; Worst:=-1; end;
    end;
    GroupCount:=First+GroupLimit;
  end;
  procedure AddBackground(var Target:TBackground; const Glue:TTeXGlue);
  begin
    Target.Width:=Target.Width+Glue.Width;
    Target.Stretch[Glue.StretchOrder]:=Target.Stretch[Glue.StretchOrder]+Glue.Stretch;
    Target.Shrink[Glue.ShrinkOrder]:=Target.Shrink[Glue.ShrinkOrder]+Glue.Shrink;
    if Glue.StretchOrder>Target.Highest then Target.Highest:=Glue.StretchOrder;
    if Glue.ShrinkOrder>Target.Highest then Target.Highest:=Glue.ShrinkOrder;
  end;
  procedure AddCut(Index:Integer);
  begin
    if C=Length(Cuts) then SetLength(Cuts,Max(32,C*2));
    Cuts[C].Index:=Index; Cuts[C].ContentFinish:=LastContent; Inc(C);
  end;
  function Discardable(const Item:TTeXInlineItem):Boolean; inline;
  begin
    Result:=(Item.Glue and not Item.KeepGlue) or (Item.PenaltyNode and (Item.Penalty>-10000));
  end;
  function FirstContent(Index:Integer):Integer;
  begin
    Result:=Index;
    while (Result<N) and Discardable(Items[Result]) and
      ((Result>0) or (not Items[Result].ExplicitGlue and (Items[Result].StretchOrder=goNormal))) do Inc(Result);
  end;
  function FitsSingleLine(out Fit:TTeXLine):Boolean;
  var First,After,Index:Integer; Weight,Used,Limit:Double; StretchOrder:TGlueOrder;
  begin
    StretchOrder:=Background[True].Highest;
    while (StretchOrder>goNormal) and (Background[True].Stretch[StretchOrder]=0) do Dec(StretchOrder);
    if StretchOrder=goNormal then Exit(False);
    Weight:=Background[True].Stretch[StretchOrder];
    First:=FirstContent(0); After:=N;
    while (After>First) and Discardable(Items[After-1]) do Dec(After);
    if First>=After then Exit(False);
    Used:=0; Limit:=FirstWidth-Background[True].Width;
    for Index:=First to After-1 do begin
      if (Items[Index].StretchOrder>=StretchOrder) or
         (Items[Index].BreakAfter and (Items[Index].Penalty<0)) then Exit(False);
      Used:=Used+Items[Index].Width;
      if Used>Limit then Exit(False);
    end;
    { An unpenalized line with zero badness has the lowest possible cost.
      Skip the breakpoint search and its temporary arrays in this case. }
    Fit:=Default(TTeXLine); Fit.Finish:=N;
    Fit.ContentFirst:=First; Fit.ContentFinish:=After;
    Fit.GlueOrder:=StretchOrder; Fit.Ratio:=(Limit-Used)/Weight; Result:=True;
  end;
begin
  Result:=nil; N:=Length(Items); if N=0 then Exit;
  if Penalties=nil then Penalties:=@DefaultPenalties;
  FirstPass:=Ord((Mode=bpHyphenated) or (Penalties^[lpPreTolerance]<0));
  if Mode=bpPreliminary then LastPass:=0 else LastPass:=1+Ord(Emergency>0);
  if FirstPass>LastPass then Exit;
  LastLine:=Max(0,High(Measures)); FirstWidth:=Width;
  if Measures<>nil then FirstWidth:=Measures[0].Width;
  FirstWidth:=FirstWidth+FirstLineExtra;
  if Measures=nil then Largest:=Max(Width,FirstWidth) else Largest:=Max(FirstWidth,Measures[0].Width);
  for I:=1 to High(Measures) do Largest:=Max(Largest,Measures[I].Width);
  Background[False]:=Default(TBackground);
  AddBackground(Background[False],Skips[psLeft]); AddBackground(Background[False],Skips[psRight]);
  Background[True]:=Background[False]; AddBackground(Background[True],Skips[psFinal]);
  if FitsSingleLine(Line) then begin SetLength(Result,1); Result[0]:=Line; Exit; end;
  MaxOrder:=goNormal;
  for I:=0 to N-1 do begin
    if Items[I].StretchOrder>MaxOrder then MaxOrder:=Items[I].StretchOrder;
    if Items[I].ShrinkOrder>MaxOrder then MaxOrder:=Items[I].ShrinkOrder;
  end;
  SetLength(Totals,N+1);
  for Level:=goNormal to MaxOrder do begin SetLength(Stretch[Level],N+1); SetLength(Shrink[Level],N+1); end;
  C:=0; LastContent:=0; AddCut(0);
  Monotone:=(Skips[psLeft].ShrinkOrder=goNormal) and (Skips[psRight].ShrinkOrder=goNormal) and (Skips[psFinal].ShrinkOrder=goNormal);
  for I:=0 to N-1 do begin
    if (Items[I].Shrink<0) or (Items[I].Width<Items[I].Shrink) or (Items[I].ShrinkOrder<>goNormal) then Monotone:=False;
    Totals[I+1]:=Totals[I]+Items[I].Width;
    for Level:=goNormal to MaxOrder do begin
      Stretch[Level][I+1]:=Stretch[Level][I]; Shrink[Level][I+1]:=Shrink[Level][I];
    end;
    Order:=Items[I].StretchOrder; Stretch[Order][I+1]:=Stretch[Order][I+1]+Items[I].Stretch;
    Order:=Items[I].ShrinkOrder; Shrink[Order][I+1]:=Shrink[Order][I+1]+Items[I].Shrink;
    if not Discardable(Items[I]) then LastContent:=I+1;
    if Items[I].BreakAfter and (Items[I].Penalty<10000) and ((I<N-1) or (Items[I].Penalty<=-10000)) then AddCut(I+1);
  end;
  AddCut(N); SetLength(Cuts,C); Start:=0;
  for I:=0 to High(Cuts) do begin
    Start:=FirstContent(Max(Start,Cuts[I].Index));
    Cuts[I].ContentFirst:=Start;
  end;
  SetLength(Groups,Min(1024,C)); SetLength(GroupAt,LastLine+1);
  GroupLimit:=EnsureRange(32768 div C,4,64);
  BestFit:=-1; BestGroup:=-1;
  for Pass:=FirstPass to LastPass do begin
    if Pass=0 then Threshold:=Penalties^[lpPreTolerance] else Threshold:=Penalties^[lpTolerance];
    Threshold:=Min(10000,Threshold);
    FinalPass:=(Pass=LastPass) and (Mode<>bpPreliminary);
    if Pass=2 then Extra:=Emergency else Extra:=0;
    GroupCount:=0; AddGroup(0,0); Groups[0].States[1].Cost:=0; FirstActive:=0;
    FillChar(GroupAt[0],Length(GroupAt)*SizeOf(Integer),0);
    for I:=1 to High(Cuts) do begin
      Cuts[I].FirstGroup:=GroupCount;
      Finish:=Cuts[I].ContentFinish;
      EndLine:=I=High(Cuts); Penalty:=0; if not EndLine then Penalty:=Items[Cuts[I].Index-1].Penalty;
      Margins:=@Background[EndLine]; Highest:=MaxOrder;
      if Margins^.Highest>Highest then Highest:=Margins^.Highest;
      Lower:=FirstActive; HasStart:=False;
      if not Monotone then Lower:=Max(Lower,I-256);
      { Groups are appended in cut order. Jump directly between reachable
        starts, even when every candidate in the first pass is infeasible. }
      PreviousGroup:=Cuts[I].FirstGroup;
      while PreviousGroup>0 do begin
        J:=Groups[PreviousGroup-1].Cut; if J<Lower then Break;
        PreviousGroup:=Cuts[J].FirstGroup;
        Start:=Cuts[J].ContentFirst;
        if Start>=Finish then begin
          if not (EndLine and (FirstActive>0) and (J=FirstActive)) then Continue;
          Start:=Finish;
        end;
        Natural:=Totals[Finish]-Totals[Start]+Margins^.Width;
        if not EndLine then Natural:=Natural+Items[Cuts[I].Index-1].BreakWidth;
        { Earlier starts cannot fit once even maximum shrink is too wide.
          Negative kerns disable this bound; the fallback pass is unchanged. }
        if (HasStart or not FinalPass) and Monotone and
          (Natural-Margins^.Shrink[goNormal]-Shrink[goNormal][Finish]+Shrink[goNormal][Start]>Largest+1e-7) then Break;
        { Until TeX's last_special_line, routes to the same breakpoint
          can leave different widths for the next line. Keep their fitness
          classes separate, then combine all later lines in one group. }
        for Source:=Cuts[J].FirstGroup to Cuts[J+1].FirstGroup-1 do begin
          Next:=Groups[Source].NextLine;
          if J=0 then Delta:=FirstWidth-Natural
          else if Measures=nil then Delta:=Width-Natural
          else Delta:=Measures[Next].Width-Natural;
          Ratio:=0; Order:=goNormal;
          if Delta>=0 then begin
            for Level:=Highest downto goFi do begin
              Available:=Margins^.Stretch[Level];
              if Level<=MaxOrder then Available:=Available+Stretch[Level][Finish]-Stretch[Level][Start];
              if Abs(Available)>1e-9 then begin Order:=Level; Break; end;
            end;
            if Order<>goNormal then begin
              Ratio:=Delta/Available; Bad:=0;
            end else begin
              Available:=Margins^.Stretch[goNormal]+Stretch[goNormal][Finish]-Stretch[goNormal][Start];
              { Emergency stretch relaxes the search. TeX packs the chosen
                lines with their actual glue, including on the last pass. }
              Bad:=TeXBadness(Delta,Available+Extra);
              if Available<>0 then Ratio:=Delta/Available;
            end;
            F:=1; if Bad>12 then F:=2; if Bad>99 then F:=3;
          end else begin
            Available:=0;
            for Level:=Highest downto goNormal do begin
              Available:=Margins^.Shrink[Level];
              if Level<=MaxOrder then Available:=Available+Shrink[Level][Finish]-Shrink[Level][Start];
              if Available>0 then begin Order:=Level; Break; end;
            end;
            Bad:=TeXBadness(-Delta,Available);
            if Available>0 then Ratio:=Delta/Available else Ratio:=-2;
            if Order<>goNormal then Bad:=0 else if -Delta>Available+1e-7 then Bad:=10001; F:=1; if Bad>12 then F:=0;
          end;
          Artificial:=FinalPass and not HasStart and (Bad>Threshold) and
            ((Bad>10000) or EndLine or (Penalty<=-10000));
          HasStart:=True;
          if (Bad>Threshold) and not Artificial then Continue;
          Cost:=Sqr(Min(10000.0,Abs(Double(Penalties^[lpLine])+Bad)));
          if Penalty>=0 then Cost:=Cost+Sqr(Penalty)
          else if Penalty> -10000 then Cost:=Cost-Sqr(Penalty);
          if (J>0) and Items[Cuts[J].Index-1].Flagged then begin
            if EndLine then Cost:=Cost+Penalties^[lpFinalHyphen]
            else if Items[Cuts[I].Index-1].Flagged then Cost:=Cost+Penalties^[lpDoubleHyphen];
          end;
          if Artificial then begin
            { TeX forces the last surviving fitness class after pruning
              paths above the adjacent-fitness demerit allowance. }
            Cost:=0; Ceiling:=Groups[Source].States[0].Cost;
            for PF:=1 to 3 do Ceiling:=Min(Ceiling,Groups[Source].States[PF].Cost);
            Ceiling:=Ceiling+Abs(Int64(Penalties^[lpAdjacent]));
          end;
          if Next<LastLine then Inc(Next);
          if EndLine then Next:=0;
          Dest:=GroupAt[Next];
          if Dest<Cuts[I].FirstGroup then begin
            Dest:=AddGroup(I,Next); GroupAt[Next]:=Dest;
          end;
          { Earlier breaks win ties in the active list before easy_line.
            After that point the most recent breakpoint wins. }
          Candidate:=@Groups[Dest].States[F];
          for PF:=0 to 3 do begin
            if Artificial and (Groups[Source].States[PF].Cost>Ceiling) then Continue;
            Best:=Cost+Groups[Source].States[PF].Cost;
            if not Artificial and (Abs(F-PF)>1) then Best:=Best+Penalties^[lpAdjacent];
            if (Best<Candidate^.Cost) or ((Best=Candidate^.Cost) and (Best<1E100) and
               (Groups[Source].NextLine<LastLine)) then begin
              Candidate^.Cost:=Best; Candidate^.Previous:=Source; Candidate^.Fit:=PF;
              Candidate^.Shrinking:=Delta<0; Candidate^.Ratio:=Ratio; Candidate^.GlueOrder:=Order;
            end;
            if Artificial then Break;
          end;
        end;
      end;
      if GroupCount-Cuts[I].FirstGroup>GroupLimit then TrimGroups(Cuts[I].FirstGroup);
      if Penalty<=-10000 then FirstActive:=I;
    end;
    Best:=1E100;
    for Dest:=Cuts[High(Cuts)].FirstGroup to GroupCount-1 do
      for F:=0 to 3 do if Groups[Dest].States[F].Cost<Best then begin
        Best:=Groups[Dest].States[F].Cost; BestFit:=F; BestGroup:=Dest;
      end;
    if BestFit>=0 then Break;
  end;
  if BestFit<0 then begin
    if Mode=bpPreliminary then Exit;
    SetLength(Result,1); Result[0].Finish:=N; Result[0].ContentFinish:=LastContent;
    Result[0].ContentFirst:=Min(Cuts[0].ContentFirst,LastContent); Exit;
  end;
  Dest:=BestGroup; F:=BestFit; K:=0;
  while Dest>0 do begin
    Source:=Groups[Dest].States[F].Previous; F:=Groups[Dest].States[F].Fit; Dest:=Source; Inc(K);
  end;
  SetLength(Result,K); Dest:=BestGroup; F:=BestFit;
  while Dest>0 do begin
    Source:=Groups[Dest].States[F].Previous;
    I:=Groups[Dest].Cut; J:=Groups[Source].Cut;
    Line.First:=Cuts[J].Index; Line.Finish:=Cuts[I].Index;
    Line.ContentFinish:=Cuts[I].ContentFinish; Line.ContentFirst:=Min(Cuts[J].ContentFirst,Line.ContentFinish);
    Line.GlueOrder:=Groups[Dest].States[F].GlueOrder; Line.Ratio:=Groups[Dest].States[F].Ratio;
    Line.Shrinking:=Groups[Dest].States[F].Shrinking;
    if Line.Shrinking and (Line.GlueOrder=goNormal) then Line.Ratio:=Max(-1,Line.Ratio);
    Line.Hyphenated:=(I<High(Cuts)) and (Items[Cuts[I].Index-1].BreakWidth>0);
    Dec(K); Result[K]:=Line;
    F:=Groups[Dest].States[F].Fit; Dest:=Source;
  end;
end;
end.
