{ SPDX-License-Identifier: GPL-3.0-or-later }
function TParagraphDraft.DraftLengths(Em,LineWidth,PixelsPerPoint:Double):TLengthContext;
begin
  if Macros<>nil then Result:=Macros.Lengths else Result:=FontLengths(MathFontPoints(0),LineWidth/PixelsPerPoint);
  Result.Put(lmHSize,LineWidth/PixelsPerPoint);
  if FLineWidth>0 then LineWidth:=FLineWidth;
  Result.Put(lmLineWidth,LineWidth/PixelsPerPoint);
  Result.Put(lmEm,Em/PixelsPerPoint); Result.Put(lmEx,Em/PixelsPerPoint*0.430556);
  SetTextLengths(Result,FTextStyle);
end;
function TParagraphDraft.DraftDimension(const Value:string; Em,LineWidth:Double; Fallback:Integer; PixelsPerPoint:Double):Integer;
var Points:Double;
begin
  if (Value='') or (PixelsPerPoint<=0) or
     not TryTeXLength(Value,DraftLengths(Em,LineWidth,PixelsPerPoint),Points,[loExpression]) then Exit(Fallback);
  Result:=EnsureRange(Round(Points*PixelsPerPoint),0,10000);
end;
function LastBoxBaseline(Box:TDraftBox):Integer;
var I:Integer; Child:TDraftBox;
begin
  Result:=Box.Baseline;
  for I:=0 to Box.Children.Count-1 do begin
    Child:=TDraftBox(Box.Children[I]);
    if HasLineBaseline(Child) then
      Result:=Max(Result,Child.Y+Child.Baseline);
  end;
end;
function TParagraphDraft.BoxDimension(const Value:string; Box:TDraftBox; Size,LineWidth,Default:Integer; Vertical:Boolean):Integer;
var Above:Integer; Points,Pixels:Double; Lengths:TLengthContext;
begin
  Pixels:=FPointPixels;
  if (Value='') or (Pixels<=0) then Exit(Default);
  Lengths:=DraftLengths(MeasureEm(Size),LineWidth,Pixels);
  if Box<>nil then begin
    Above:=Box.Baseline; if Vertical then Above:=LastBoxBaseline(Box);
    Lengths.Put(lmWidth,Box.W/Pixels); Lengths.Put(lmHeight,Above/Pixels);
    Lengths.Put(lmDepth,(Box.H-Above)/Pixels);
  end;
  if not TryTeXLength(Value,Lengths,Points,[loExpression]) then Exit(Default);
  Result:=EnsureRange(Round(Points*Pixels),-10000,10000);
end;
procedure TParagraphDraft.PositionParagraphBox(Box,Body:TDraftBox; Size:Integer; const Position,Inner,HeightSpec:string);
var Above,Depth,Target:Integer; Align:string;
begin
  { ltboxes: pack the vertical list before choosing vtop, vbox or vcenter.
    A trailing vss removes the depth; a leading vss makes vtop's height zero. }
  Above:=LastBoxBaseline(Body); Depth:=Max(0,Body.H-Above); Body.Y:=0;
  Box.W:=Body.W; Box.H:=Body.H; Align:=Inner;
  if HeightSpec<>'' then begin
    if Align='' then Align:=Position;
    Target:=Max(0,BoxDimension(HeightSpec,Body,Size,Body.W,Above,True));
    if (Align='b') or (Align='r') then Body.Y:=Target-Above
    else if (Align<>'t') and (Align<>'l') and (Align<>'s') then Body.Y:=(Target-Body.H) div 2;
    if (Align<>'b') and (Align<>'r') and (Align<>'s') then Depth:=0;
    Above:=Target; Box.H:=Above+Depth;
  end;
  if Position='b' then Box.Baseline:=Above
  else if Position='t' then begin
    Box.Baseline:=Body.Baseline;
    if (HeightSpec<>'') and (Align<>'t') and (Align<>'l') and (Align<>'s') then Box.Baseline:=0;
  end else Box.Baseline:=(Box.H+1) div 2+Round(MeasureEm(Size)*0.25);
end;
function TParagraphDraft.TableBox(Node:TMathNode; Size:Integer; out PreSkip,PostSkip:Integer):TDraftBox;
var Model:TTeXTable; D:TParagraphDraft; Row,Cell:TMathNode; CellBox,CellFrame:TDraftBox;
    I,J,K,N,Pad,X,Y,TargetWidth,Top,Bottom,Extra,RuleWidth,RuleGap,StrutAbove,StrutBelow,OrderIndex,LeftPad,RightPad,OwnerRow,OwnerCol,SpanWidth,SpanHeight,Pass,FlexCount,FlexWidth,TotalWidth:Integer;
    Widths,Heights,Above,RowSkips,RowTops,BoundaryPads:array of Integer; Cells:TObjectList; Em,Points,BaseSkip,Stretch:Double; Settings,Skip:string;
    Order:TTableRowOrder; Caption:Boolean; Span:TTableSpan; Alignment,Material,OddColor,EvenColor,ColorName,ColorModel,Command:string; ReplacePadding:Boolean;
    ColorPosition,StripeStart:Integer; Background:TColor;
    Paged:Boolean; ColumnStart:string; CaptionWidth:Integer;
    Remainder,RowError:Double;
    Edges:array of record Top,Cell,Rule:Integer; Keep:Boolean; end;
  function MatchesRows:Boolean;
  var R:Integer; Part:TMathNode;
  begin
    Result:=False;
    if Model.Rows.Count<>Node.Children.Count then Exit;
    for R:=0 to Model.Rows.Count-1 do begin
      Part:=TMathNode(Node.Children[R]);
      if (Part.Kind<>mkTableRow) or (Part.Children.Count<>TTableRow(Model.Rows[R]).Cells.Count) then Exit;
    end;
    Result:=True;
  end;
  function Pixels(Metric:TBoxMetric):Integer;
  begin Result:=EnsureRange(Round(Points*FStyles.BoxPoints(Metric,Macros)),0,10000); end;
  function ColorDirective(const Source,Name:string; out Color:TColor):Boolean;
  var P:Integer; Cmd,Model,Value:string;
  begin
    Result:=False; if Pos(Name,Source)=0 then Exit;
    P:=1;
    while NextTeXCommand(Source,P,Cmd) do begin
      if Cmd<>Name then Continue;
      Model:=ReadTeXGroup(Source,P,'[',']'); Value:=ReadTeXGroup(Source,P,'{','}');
      Color:=DocumentColor(Value,Model,Settings); Result:=True;
    end;
  end;
  procedure Line(Target:TDraftBox; X1,Y1,X2,Y2,Count:Integer; Stroke:Integer=0);
  var L:Integer;
  begin
    for L:=1 to Count do begin
      N:=Length(Target.Lines); SetLength(Target.Lines,N+1);
      Target.Lines[N].A:=Point(X1,Y1); Target.Lines[N].B:=Point(X2,Y2);
      Target.Lines[N].Width:=Stroke;
      if X1=X2 then begin Inc(X1,RuleGap); Inc(X2,RuleGap); end else begin Inc(Y1,RuleGap); Inc(Y2,RuleGap); end;
    end;
  end;
  procedure Boundary(Target:TDraftBox; var AtY:Integer; Edge:Integer);
  var Details:TTableRuleStyle; Count,Stroke,C,L,X:Integer;
  begin
    if Edge<0 then Details:=Model.SectionRules[-Edge] else Details:=Model.RuleStyle(Edge);
    if Details.Gap<>'' then Inc(AtY,DraftDimension(Details.Gap,Em,FMathWidth,0,Points));
    Stroke:=RuleWidth;
    if Details.Kind<>'' then begin
      case Details.Kind of
        'toprule','bottomrule':Stroke:=Pixels(lmHeavyRuleWidth);
        'cmidrule':Stroke:=Pixels(lmMidRuleWidth);
        else Stroke:=Pixels(lmLightRuleWidth);
      end;
      if Details.Width<>'' then Stroke:=DraftDimension(Details.Width,Em,FMathWidth,Stroke,Points);
      if Details.Above<>'' then Inc(AtY,DraftDimension(Details.Above,Em,FMathWidth,0,Points))
      else if Details.Kind<>'toprule' then Inc(AtY,Pixels(lmAboveRuleSep));
    end;
    Count:=Details.Count;
    if (Edge<0) and (Length(Details.Segments)=0) then Line(Target,0,AtY,Target.W,AtY,Count,Stroke)
    else begin
      X:=0;
      for C:=0 to High(Widths) do begin
        if Edge>=0 then L:=Model.HorizontalLine(Edge,C)
        else begin
          L:=Details.Count;
          if C<Length(Details.Segments) then Inc(L,Max(0,Details.Segments[C]));
        end;
        Count:=Max(Count,L);
        Line(Target,X,AtY,X+Widths[C],AtY,L,Stroke); Inc(X,Widths[C]);
      end;
    end;
    if Count>0 then Inc(AtY,Stroke+(Count-1)*RuleGap);
    if Details.Below<>'' then Inc(AtY,DraftDimension(Details.Below,Em,FMathWidth,0,Points))
    else if (Details.Kind<>'') and (Details.Kind<>'bottomrule') then Inc(AtY,Pixels(lmBelowRuleSep));
  end;
  function TableSkip(const Name:string):Integer;
  var Value:TTeXQuantity; At:Integer;
  begin
    At:=1;
    if (Macros<>nil) and Macros.Lengths.Resolve(Name,'',At,Value) then
      Result:=Round(Points*Value.Value/ScaledPointsPerPoint)
    else Result:=Round(12*Points);
  end;
  function TableInset(BoxWidth:Integer):Integer;
  var L,R:TTeXQuantity; Available,At:Integer; Space,Total:Double;
  begin
    Available:=FMathWidth-BoxWidth;
    case Model.Placement of
      'l':Exit(0);
      'r':Exit(Available);
      'c':Exit(Available div 2);
    end;
    At:=1;
    if (Macros=nil) or not Macros.Lengths.Resolve('LTleft','',At,L) or
       not Macros.Lengths.Resolve('LTright','',At,R) then Exit(Available div 2);
    Result:=Round(L.Value/ScaledPointsPerPoint*Points);
    Space:=Available-Result-R.Value/ScaledPointsPerPoint*Points;
    if (Space<=0) or (L.StretchOrder<R.StretchOrder) then Exit;
    Total:=L.Stretch;
    if L.StretchOrder=R.StretchOrder then Total:=Total+R.Stretch;
    if Total>0 then Inc(Result,Round(Space*L.Stretch/Total));
  end;
  procedure SplitLongTable;
  var Bands:array[1..4] of TDraftBox; Store:TDraftBox;
      Frame:TDraftBox; Part:TLongTableRow; R,Last,Section,Start,Total:Integer;
    procedure AppendRange(Target:TDraftBox; A,B:Integer);
    var K,L,Shift:Integer; Item:TDraftBox;
    begin
      Shift:=Target.H-Edges[A].Top;
      for K:=Edges[A].Cell to Edges[B].Cell-1 do begin
        Item:=TDraftBox(Frame.Children.Transfer(K,Target.Children)); Inc(Item.Y,Shift);
      end;
      L:=Length(Target.Lines); SetLength(Target.Lines,L+Edges[B].Rule-Edges[A].Rule);
      for K:=Edges[A].Rule to Edges[B].Rule-1 do begin
        Target.Lines[L]:=Frame.Lines[K]; Inc(Target.Lines[L].A.Y,Shift); Inc(Target.Lines[L].B.Y,Shift); Inc(L);
      end;
      Target.Baseline:=Target.H+RowTops[A]-Edges[A].Top+Above[A];
      Inc(Target.H,Edges[B].Top-Edges[A].Top);
    end;
    procedure PrepareBand(Index:Integer);
    begin
      if Bands[Index]<>nil then Exit;
      Bands[Index]:=TDraftBox.Create; Store.Children.Add(Bands[Index]);
      Bands[Index].Shape:=9; Bands[Index].W:=Frame.W; Bands[Index].Color:=Frame.Color;
      Bands[Index].Art.AccentHeight:=Frame.Art.AccentHeight;
    end;
    procedure AddBand(Index:Integer);
    var Band:TDraftBox;
    begin
      Band:=Bands[Index]; if Band=nil then Exit;
      Part.Children.Add(Store.Children.Extract(Band)); Band.Y:=Part.H; Inc(Part.H,Band.H);
    end;
  begin
    Total:=Model.Rows.Count; Start:=0;
    while (Start<Total) and (TTableRow(Model.Rows[Start]).Section<>0) do Inc(Start);
    if Start=Total then Exit;
    Frame:=Result; Result:=TDraftBox.Create;
    try
      Result.W:=Frame.W; Store:=TDraftBox.Create; Store.Covered:=True;
      Part:=TLongTableRow.Create; Result.Children.Add(Part); Part.Children.Add(Store);
      FillChar(Bands,SizeOf(Bands),0);
      R:=0;
      while R<Start do begin
        Section:=TTableRow(Model.Rows[R]).Section; Last:=R+1;
        while (Last<Start) and (TTableRow(Model.Rows[Last]).Section=Section) do Inc(Last);
        PrepareBand(Section);
        AppendRange(Bands[Section],R,Last); R:=Last;
      end;
      for Section:=1 to 4 do with Model.SectionRules[Section] do begin
        if (Count=0) and (Length(Segments)=0) and (Gap='') then Continue;
        PrepareBand(Section);
        Boundary(Bands[Section],Bands[Section].H,-Section);
        Bands[Section].Baseline:=Bands[Section].H;
      end;
      for R:=Start to Total-1 do begin
        if R>Start then begin Part:=TLongTableRow.Create; Result.Children.Add(Part); end;
        Part.W:=Frame.W; Part.Y:=Result.H; Part.Shape:=9; Part.Color:=Frame.Color;
        Part.Size:=Frame.Size; Part.Art.AccentHeight:=Frame.Art.AccentHeight;
        Part.StartsPageLine:=True; Part.KeepWithNext:=Edges[R].Keep;
        Part.RowStart:=Node.SourceStart; if R>Start then Inc(Part.RowStart,TTableRow(Model.Rows[R]).Start);
        if R>Start then Part.Head:=Bands[2]
        else if Model.HasFirstHead then AddBand(1) else AddBand(2);
        AppendRange(Part,R,R+1);
        if R<Total-1 then Part.Foot:=Bands[3]
        else if Model.HasLastFoot then AddBand(4) else AddBand(3);
        Inc(Result.H,Part.H);
      end;
    finally Frame.Free; end;
  end;
begin
  PreSkip:=0; PostSkip:=0;
  Model:=TTeXTable.Create; Cells:=TObjectList.Create(True); D:=TParagraphDraft.Create;
  try
    if not Model.Load(Node.TeX) or not MatchesRows then begin
      { A partial expansion can change alignment tokens while editing. }
      Cell:=SourceCommand(Node.TeX);
      try
        Cell.ID:=Node.ID; TMathNode(Cell.Children[0]).ID:=Node.ID;
        Exit(DefinitionBox(Cell,Size,Max(1,FMathWidth)));
      finally Cell.Free; end;
    end;
    InheritDraft(D);
    Paged:=PageLayout and (Model.Environment='longtable');
    if Paged then SetLength(Edges,Model.Rows.Count+1);
    Result:=TDraftBox.Create; Result.Shape:=9; Result.ID:=Node.ID; Result.Size:=Size;
    try
    Em:=MeasureEm(Size); Points:=FPointPixels;
    CaptionWidth:=FMathWidth;
    if Model.Environment='longtable' then begin
      PreSkip:=TableSkip('LTpre'); PostSkip:=TableSkip('LTpost');
      CaptionWidth:=Min(FMathWidth,DraftDimension('\LTcapwidth',Em,FMathWidth,Round(4*72.27*Points),Points));
    end;
    Settings:=HeadingContext+Copy(FSource,1,Node.SourceStart);
    Result.Color:=FDefaultColor; ColorDirective(Settings,'arrayrulecolor',Result.Color);
    StripeStart:=MaxInt; OddColor:=''; EvenColor:=''; ColorPosition:=1;
    while NextTeXCommand(Settings,ColorPosition,Command) do begin
      if Command='rowcolors' then begin
        ReadTeXGroup(Settings,ColorPosition,'[',']'); StripeStart:=StrToIntDef(ReadTeXGroup(Settings,ColorPosition,'{','}'),1);
        OddColor:=ReadTeXGroup(Settings,ColorPosition,'{','}'); EvenColor:=ReadTeXGroup(Settings,ColorPosition,'{','}');
      end;
    end;
    Pad:=Pixels(lmTabColSep);
    RuleWidth:=Pixels(lmArrayRuleWidth);
    RuleGap:=Pixels(lmDoubleRuleSep);
    Result.Art.AccentHeight:=RuleWidth;
    BaseSkip:=FTextStyle.Baseline*FTextStyle.Spread*Points;
    Stretch:=FStyles.ArrayStretch(Macros);
    Extra:=Pixels(lmExtraRowHeight);
    StrutAbove:=Round((BaseSkip*0.7+Extra)*Stretch); StrutBelow:=Round(BaseSkip*0.3*Stretch);
    RowError:=(BaseSkip+Extra)*Stretch-StrutAbove-StrutBelow;
    SetLength(BoundaryPads,Model.Columns.Count+1);
    for J:=0 to Model.Columns.Count do begin
      Material:=Model.BoundaryMaterial(J,ReplacePadding);
      BoundaryPads[J]:=Pad; if ReplacePadding then BoundaryPads[J]:=0;
      { Dimension-only intercolumn material supplies its own gap. }
      if Material<>'' then BoundaryPads[J]:=BoundaryPads[J]+Max(0,DraftDimension(Material,Em,FMathWidth,0,Points)) div 2;
    end;
    SetLength(Widths,Model.Columns.Count); SetLength(Heights,Node.Children.Count); SetLength(Above,Node.Children.Count);
    SetLength(RowSkips,Node.Children.Count); SetLength(RowTops,Node.Children.Count);
    FlexCount:=0; FlexWidth:=0;
    if Model.Environment='tabularx' then for J:=0 to Model.Columns.Count-1 do
      if Model.ColumnAlignment(J)='X' then Inc(FlexCount);
    TotalWidth:=DraftDimension(Model.WidthSpec,Em,FMathWidth,FMathWidth,Points);
    for Pass:=0 to Ord(FlexCount>0) do begin
    if Pass>0 then begin
      FlexWidth:=TotalWidth;
      for J:=0 to High(Widths) do if Model.ColumnAlignment(J)='X' then begin
        Dec(FlexWidth,BoundaryPads[J]+BoundaryPads[J+1]); Widths[J]:=0;
      end else Dec(FlexWidth,Widths[J]);
      FlexWidth:=Max(1,FlexWidth div FlexCount); Cells.Clear;
      for I:=0 to High(Heights) do begin Heights[I]:=0; Above[I]:=0; end;
    end;
    for I:=0 to Node.Children.Count-1 do begin
      Row:=TMathNode(Node.Children[I]);
      Caption:=TTableRow(Model.Rows[I]).Caption;
      Skip:=TTableRow(Model.Rows[I]).ExtraSpace;
      if Copy(Trim(Skip),1,1)='-' then RowSkips[I]:=-DraftDimension(Copy(Trim(Skip),2,MaxInt),Em,FMathWidth,0,Points)
      else RowSkips[I]:=DraftDimension(Skip,Em,FMathWidth,0,Points);
      for J:=0 to Model.Columns.Count-1 do begin
        OwnerRow:=I; OwnerCol:=J;
        if Model.CellOwner(OwnerRow,OwnerCol) then begin Cells.Add(TDraftBox.Create); Continue; end;
        Span:=Model.CellSpan(I,J); Alignment:=Model.ColumnAlignment(J,I);
        LeftPad:=BoundaryPads[J]; RightPad:=BoundaryPads[Min(High(BoundaryPads),J+Span.Columns)];
        D.TextStyleSeed:=FTextStyle;
        ColumnStart:=Model.ColumnBefore(J,I);
        if ColumnStart<>'' then ApplyTextStyle(D.TextStyleSeed,ColumnStart,Directory);
        if J<Row.Children.Count then Cell:=TMathNode(Row.Children[J]) else Cell:=nil;
        { l/c/r cells have their natural width; only p/m/b columns wrap. }
        TargetWidth:=100000;
        if (Alignment='X') and (Pass>0) then TargetWidth:=FlexWidth;
        if Caption then TargetWidth:=CaptionWidth;
        if Alignment[1] in ['p','m','b'] then begin
          K:=2; TargetWidth:=DraftDimension(ReadTeXGroup(Alignment,K,'{','}'),Em,FMathWidth,TargetWidth,FPointPixels);
        end;
        if (Span.Width<>'') and (Span.Width<>'*') and (Span.Width<>'=') then
          TargetWidth:=DraftDimension(Span.Width,Em,FMathWidth,TargetWidth,Points);
        D.TableCellLayout:=not Caption;
        if Cell<>nil then begin
          D.Layout(FCanvas,Cell,TargetWidth+20,True,FMathBaseSize,FLayout,FSource,FScale,MeasureEm(FMathBaseSize));
          CellBox:=D.FRoot; D.FRoot:=nil; CellBox.ID:=Cell.ID;
          CellBox.W:=0; Top:=MaxInt; Bottom:=0; CellBox.Baseline:=0;
          for K:=0 to CellBox.Children.Count-1 do begin
            with TDraftBox(CellBox.Children[K]) do begin
              Dec(X,10); Dec(Y,10); CellBox.W:=Max(CellBox.W,X+W);
              if (Trim(Text)<>'') or (Shape<>0) or (Children.Count>0) then begin
                if Top=MaxInt then CellBox.Baseline:=Y+Baseline;
                Top:=Min(Top,Y+D.InkTop(TDraftBox(CellBox.Children[K])));
                Bottom:=Max(Bottom,Y+D.InkBottom(TDraftBox(CellBox.Children[K])));
              end;
            end;
          end;
          if Top=MaxInt then begin Top:=0; Bottom:=StrutAbove+StrutBelow; CellBox.W:=16; CellBox.Baseline:=StrutAbove; end;
          CellBox.OffsetChildren(0,-Top);
          Dec(CellBox.Baseline,Top); CellBox.H:=Bottom-Top;
        end else begin CellBox:=TDraftBox.Create; CellBox.W:=16; CellBox.H:=StrutAbove+StrutBelow; CellBox.Baseline:=StrutAbove; end;
        if (Alignment[1] in ['p','m','b']) or ((Alignment='X') and (Pass>0)) then CellBox.W:=Max(CellBox.W,TargetWidth);
        if (Cell<>nil) and (Trim(Copy(Cell.TeX,1,MathSourceLength(Cell)-Length(Cell.Suffix)))='') and
          (CellBox.Children.Count>0) then begin
          TDraftBox(CellBox.Children[0]).Shape:=3; TDraftBox(CellBox.Children[0]).W:=16;
        end;
        Cells.Add(CellBox);
        if not Caption and (Paged or not Row.Hidden) and (Span.Columns=1) then Widths[J]:=Max(Widths[J],CellBox.W+LeftPad+RightPad);
        if Abs(Span.Rows)>1 then begin
          Heights[I]:=Max(Heights[I],StrutBelow); Above[I]:=Max(Above[I],StrutAbove); Continue;
        end;
        if Caption and (J=0) then Heights[I]:=Max(Heights[I],CellBox.H-CellBox.Baseline+Round(BaseSkip))
        else Heights[I]:=Max(Heights[I],Max(StrutBelow,CellBox.H-CellBox.Baseline));
        Above[I]:=Max(Above[I],Max(StrutAbove,CellBox.Baseline));
      end;
      { Positive \\[skip] extends the strut depth, rather than adding space
        below a cell whose contents already extend farther down. }
      Heights[I]:=Max(Heights[I],StrutBelow+Max(0,RowSkips[I]));
    end;
    end;
    if Model.HasSpans then for I:=0 to Model.Rows.Count-1 do for J:=0 to Model.Columns.Count-1 do begin
      Span:=Model.CellSpan(I,J); if Span.Columns<=1 then Continue;
      SpanWidth:=0; for K:=J to Min(High(Widths),J+Span.Columns-1) do Inc(SpanWidth,Widths[K]);
      K:=Min(High(Widths),J+Span.Columns-1);
      Inc(Widths[K],Max(0,TDraftBox(Cells[I*Model.Columns.Count+J]).W+BoundaryPads[J]+BoundaryPads[K+1]-SpanWidth));
    end;
    Result.W:=0; for J:=0 to High(Widths) do Inc(Result.W,Widths[J]); Y:=0;
    if Paged then begin
      SetLength(Order,Model.Rows.Count);
      for I:=0 to High(Order) do begin
        Order[I]:=I; Material:=TTableRow(Model.Rows[I]).Ending;
        Edges[I].Keep:=(Copy(Material,1,3)='\\*') or (Copy(Material,1,16)='\tabularnewline*');
      end;
    end else Order:=Model.VisualRows;
    Cells.OwnsObjects:=False;
    { Carry the fractional strut height across rows. Rounding each row
      independently can move a row over a page boundary. }
    Remainder:=0;
    if not Paged and (Model.Environment='longtable') then begin
      K:=2-Ord(Model.HasFirstHead);
      if (Length(Order)=0) or (TTableRow(Model.Rows[Order[0]]).Section<>K) then Boundary(Result,Y,-K);
    end;
    for OrderIndex:=0 to High(Order) do begin
      I:=Order[OrderIndex]; Caption:=TTableRow(Model.Rows[I]).Caption;
      if Paged then begin
        Edges[I].Top:=Y; Edges[I].Cell:=Result.Children.Count; Edges[I].Rule:=Length(Result.Lines);
      end;
      Boundary(Result,Y,I);
      if (Above[I]=StrutAbove) and (Heights[I]=StrutBelow+Max(0,RowSkips[I])) then begin
        Remainder:=Remainder+RowError;
        K:=Round(Remainder); Inc(Heights[I],K); Remainder:=Remainder-K;
      end;
      X:=0; RowTops[I]:=Y;
      for J:=0 to High(Widths) do begin
        if Caption and (J>0) then Continue;
        OwnerRow:=I; OwnerCol:=J;
        if Model.CellOwner(OwnerRow,OwnerCol) then begin Inc(X,Widths[J]); Continue; end;
        Span:=Model.CellSpan(I,J); Alignment:=Model.ColumnAlignment(J,I);
        SpanWidth:=0; for K:=J to Min(High(Widths),J+Span.Columns-1) do Inc(SpanWidth,Widths[K]);
        CellBox:=TDraftBox(Cells[I*Model.Columns.Count+J]);
        LeftPad:=BoundaryPads[J]; RightPad:=BoundaryPads[Min(High(BoundaryPads),J+Span.Columns)];
        CellBox.X:=LeftPad; CellBox.Y:=Above[I]-CellBox.Baseline;
        if Copy(Alignment,1,1)='c' then Inc(CellBox.X,(SpanWidth-LeftPad-RightPad-CellBox.W) div 2)
        else if Copy(Alignment,1,1)='r' then Inc(CellBox.X,SpanWidth-LeftPad-RightPad-CellBox.W);
        CellFrame:=TDraftBox.Create; CellFrame.ID:=CellBox.ID; CellBox.ID:=-1;
        Result.Children.Add(CellFrame); CellFrame.Children.Add(CellBox); Cells[I*Model.Columns.Count+J]:=nil;
        CellFrame.X:=X; CellFrame.Y:=Y; CellFrame.W:=SpanWidth; CellFrame.H:=Above[I]+Heights[I]; CellFrame.Baseline:=Above[I];
        Background:=clNone; ColorDirective(Model.ColumnBefore(J,I),'columncolor',Background);
        ColorName:=TTableRow(Model.Rows[I]).Color; ColorModel:=TTableRow(Model.Rows[I]).ColorModel;
        if (ColorName='') and (I+1>=StripeStart) then begin
          if Odd(I+1) then ColorName:=OddColor else ColorName:=EvenColor; ColorModel:='';
        end;
        if ColorName<>'' then Background:=DocumentColor(ColorName,ColorModel,Settings);
        ColorDirective(Span.Content,'cellcolor',Background);
        if Background<>clNone then begin CellFrame.Shape:=9; CellFrame.FillColor:=Background; end;
        CellFrame.Row:=I; CellFrame.Col:=J; Inc(X,Widths[J]);
        if Caption then begin
          CellFrame.W:=Result.W; CellBox.X:=(Result.W-CaptionWidth) div 2;
        end;
      end;
      Extra:=Min(0,RowSkips[I]);
      X:=0;
      for J:=0 to High(Widths)+1 do if not Caption then begin
        Line(Result,X,Y,X,Y+Above[I]+Heights[I]+Extra,Model.VerticalLine(I,J));
        if J<Length(Widths) then Inc(X,Widths[J]);
      end;
      Inc(Y,Above[I]+Heights[I]+Extra);
      if not Paged and (Model.Environment='longtable') then begin
        K:=TTableRow(Model.Rows[I]).Section;
        if (OrderIndex=High(Order)) or (TTableRow(Model.Rows[Order[OrderIndex+1]]).Section<>K) then begin
          if K=0 then Boundary(Result,Y,Model.Rows.Count) else Boundary(Result,Y,-K);
          if (K=0) and (OrderIndex=High(Order)) then Boundary(Result,Y,-3-Ord(Model.HasLastFoot));
        end;
      end;
    end;
    if Paged or (Model.Environment<>'longtable') then Boundary(Result,Y,Model.Rows.Count);
    if Model.HasSpans then for I:=0 to Result.Children.Count-1 do begin
      CellFrame:=TDraftBox(Result.Children[I]); Span:=Model.CellSpan(CellFrame.Row,CellFrame.Col);
      if Abs(Span.Rows)<=1 then Continue;
      Top:=CellFrame.Row; Bottom:=Top+Span.Rows-1;
      if Span.Rows<0 then begin Bottom:=Top; Inc(Top,Span.Rows+1); end;
      Top:=Max(0,Top); Bottom:=Min(High(Heights),Bottom);
      if Paged then for K:=Top to Bottom-1 do Edges[K].Keep:=True;
      SpanHeight:=RowTops[Bottom]+Above[Bottom]+Heights[Bottom]-RowTops[Top];
      CellFrame.Y:=RowTops[Top]; CellFrame.H:=SpanHeight; CellBox:=TDraftBox(CellFrame.Children[0]);
      CellBox.Y:=(SpanHeight-CellBox.H) div 2;
      if Span.Vertical='t' then CellBox.Y:=Above[Top]-CellBox.Baseline
      else if Span.Vertical='b' then CellBox.Y:=SpanHeight-Heights[Bottom]-(CellBox.H-CellBox.Baseline);
      Dec(CellBox.Y,DraftDimension(Span.Offset,Em,FMathWidth,0,Points));
    end;
    Result.H:=Y; Result.Baseline:=Y div 2+Round(Em*0.25);
    if Paged then begin
      Edges[High(Edges)].Top:=Y; Edges[High(Edges)].Cell:=Result.Children.Count;
      Edges[High(Edges)].Rule:=Length(Result.Lines);
      SplitLongTable;
    end;
    if Model.Environment='longtable' then Result.X:=TableInset(Result.W);
    except Result.Free; raise; end;
  finally D.Free; Cells.OwnsObjects:=True; Cells.Free; Model.Free; end;
end;
function TParagraphDraft.ImageDocument(const Key,Path:string):IVectorDocument;
var I:Integer;
begin
  if Key='' then Exit(nil);
  if LiveImages<>nil then begin
    LiveImages.Find(Key,I);
    if (I<LiveImages.Count) and (Pos(Key,LiveImages[I])=1) then
      Exit(TDraftImage(LiveImages.Objects[I]).Surface.VectorDocument);
  end;
  Result:=OpenVectorDocument(Path);
end;
function TParagraphDraft.CachedImage(const Key:string):TDraftImage;
var I:Integer;
begin
  if (LiveImages=nil) or (Key='') or not LiveImages.Find(Key,I) then Exit(nil);
  Result:=TDraftImage(LiveImages.Objects[I]); Result.Retain;
end;
procedure TParagraphDraft.CacheImage(const Key:string; Image:TDraftImage);
var I,Slot:Integer;
begin
  if Key='' then Exit;
  if LiveImages=nil then begin
    LiveImages:=TStringList.Create; LiveImages.CaseSensitive:=True; LiveImages.Sorted:=True;
  end;
  Image.FAsset:=Key; LiveImages.AddObject(Key,Image);
  { Keep a small working set across relayouts, even when the old paragraph
    has been released before the next one is measured. }
  Slot:=-1;
  for I:=0 to High(FImages) do begin
    if FImages[I]=nil then begin Slot:=I; Break; end;
    if FImages[I].References=1 then Slot:=I;
  end;
  if Slot<0 then Exit;
  if FImages[Slot]<>nil then FImages[Slot].Release;
  FImages[Slot]:=Image; Image.Retain;
end;
function GraphicKey(const Name,Folder,Context:string; PDFOnly:Boolean; out Path:string):string;
var FileName:string;
begin
  Result:=''; Path:=GraphicPath(Name,Folder,Context,PDFOnly);
  if (Path='') and (Name<>'') and (ExtractFileName(Name)=Name) then begin
    FileName:=Name;
    if ExtractFileExt(Name)='' then FileName:=FileName+'.pdf';
    Path:=FindTeXFile(FileName);
  end;
  Result:=PreviewFileStamp(Path);
  if Result<>'' then Result:=Path+'|'+Result+'|';
end;
function GraphicScale(const Value:string):Double;
var Format:TFormatSettings;
begin
  Format:=DefaultFormatSettings; Format.DecimalSeparator:='.';
  Result:=StrToFloatDef(Value,1,Format);
  if IsNan(Result) or IsInfinite(Result) then Exit(1);
  Result:=EnsureRange(Result,0.001,100.0);
end;
procedure ReadGraphicOptions(Values:TStrings; const Source:string);
var Entry:TDiagramOption;
begin
  for Entry in DiagramOptions(Source) do
    if not Entry.HasValue then Values.Values[Entry.Name]:='true'
    else if Entry.Name='pages' then Values.Values[Entry.Name]:=Entry.Value
    else with Entry.ValueRange do Values.Values[Entry.Name]:=Copy(Source,First+1,Last-First);
end;
function TParagraphDraft.PDFPagesBox(Node:TMathNode; Size:Integer):TDraftBox;
var P,I,Count,TargetW,TargetH:Integer; FileName,Path,Code,Command,Key:string;
    Values:TStringList; Doc:IVectorDocument;
    Pages:TPDFPageNumbers; Page,Frame:TDraftBox; Image:TDraftImage;
    PW,PH,PaperW,PaperH,Ratio,Scale:Double;
begin
  Result:=TDraftBox.Create; Result.ID:=Node.ID; Result.W:=FMathWidth;
  Result.CharCount:=UTF8Length(Node.Text); Values:=TStringList.Create;
  try
    P:=1;
    if Pos('\includepdfset',HeadingContext)>0 then while NextTeXCommand(HeadingContext,P,Command) do begin
      if Command='includepdfset' then ReadGraphicOptions(Values,ReadTeXGroup(HeadingContext,P,'{','}'));
    end;
    P:=1; ReadTeXCommand(Node.Text,P); ReadGraphicOptions(Values,ReadTeXGroup(Node.Text,P,'[',']'));
    FileName:=ReadTeXGroup(Node.Text,P,'{','}');
    Key:=GraphicKey(FileName,Directory,HeadingContext,True,Path);
    Doc:=ImageDocument(Key,Path); Count:=VectorPageCount(Doc);
    if PageLayout or (Count>0) then Pages:=PDFPageNumbers(Values.Values['pages'],Count);
    if Length(Pages)=0 then begin Count:=0; SetLength(Pages,1); end;
    DocumentPaperSize(HeadingContext,PaperW,PaperH);
    if Values.Values['landscape']='true' then begin Ratio:=PaperW; PaperW:=PaperH; PaperH:=Ratio; end;
    Scale:=GraphicScale(Values.Values['scale']);
    for I:=0 to High(Pages) do begin
      PW:=PaperW*72/72.27; PH:=PaperH*72/72.27;
      if (Count>0) and (Pages[I]>0) and (not Doc.PageSize(Pages[I],PW,PH) or (PW<=0) or (PH<=0)) then begin
        PW:=PaperW*72/72.27; PH:=PaperH*72/72.27;
      end;
      TargetW:=FMathWidth; TargetH:=Max(1,Round(TargetW*PaperH/PaperW));
      if Values.Values['fitpaper']='true' then TargetH:=Max(1,Round(TargetW*PH/PW));
      Frame:=TDraftBox.Create; Frame.W:=TargetW; Frame.H:=TargetH; Frame.Y:=Result.H;
      Frame.ID:=Node.ID; Frame.CharCount:=Result.CharCount;
      Frame.Color:=clGray; Frame.SetFrame(Ord(not HideEditingMarks));
      if Count=0 then begin
        { Keep missing files addressable, with one compact label in continuous view. }
        Code:='PDF: '+FileName;
        if Pages[I]>0 then Code:=Code+' ('+IntToStr(Pages[I])+')';
        Page:=Leaf(Code,-1,Size,0);
        if not PageLayout then Frame.H:=Max(36,Page.H+12);
        Frame.SetFrame(1); Frame.ClipChildren:=True; Frame.Children.Add(Page);
        Page.X:=Max(6,(Frame.W-Page.W) div 2); Page.Y:=(Frame.H-Page.H) div 2;
        Frame.Baseline:=Page.Y+Page.Baseline; Result.Baseline:=Frame.Baseline;
      end else if Pages[I]>0 then begin
        Page:=TDraftBox.Create; Page.Shape:=10; Page.Text:=FileName; Page.FontName:=FDefaultFont;
        Page.ID:=Node.ID; Page.CharCount:=Result.CharCount;
        Ratio:=Min(TargetW/Max(1,PW),TargetH/Max(1,PH));
        if Values.Values['noautoscale']='true' then Ratio:=FPointPixels*72.27/72;
        Page.W:=Max(1,Round(PW*Ratio*Scale)); Page.H:=Max(1,Round(PH*Ratio*Scale));
        Page.X:=(TargetW-Page.W) div 2; Page.Y:=(TargetH-Page.H) div 2;
        Code:=Key+'page:'+IntToStr(Pages[I]); Image:=CachedImage(Code);
        if Image=nil then begin
          Image:=TDraftImage.Create; Image.Surface.SetVector(Doc,Pages[I]);
          CacheImage(Code,Image);
        end;
        Page.Art.Image:=Image;
        Page.Surface.SetSourceGraphics(Node.Text); Frame.Children.Add(Page);
      end;
      Result.Children.Add(Frame); Inc(Result.H,Frame.H);
      if I<High(Pages) then Inc(Result.H,Max(1,Round(6*FMathWidth/DocumentTextWidth(HeadingContext))));
    end;
    if Count>0 then Result.Baseline:=Result.H;
  finally Values.Free; end;
end;
function TParagraphDraft.FigureBox(Node:TMathNode; Size:Integer):TDraftBox;
var P,Page:Integer; Options,FileName,Path,Asset,Key,Name,Value,Window,Origin:string;
    Doc:IVectorDocument; PW,PH:Double; Image:TDraftImage; Picture:TDraftBox;
    Clip,Viewport,Fresh:Boolean;
  procedure Crop;
  var Edges:array[0..3] of Double; Lengths:TLengthContext; I,J,A:Integer; Term:string;
      Frame:TDraftBox; W,H:Double;
  begin
    Lengths:=DraftLengths(MeasureEm(Size),FMathWidth,FPointPixels);
    J:=1;
    for I:=0 to 3 do begin
      SkipTeXSpace(Window,J); A:=J;
      while (J<=Length(Window)) and not (Window[J] in [' ',#9,#10,#13]) do Inc(J);
      if J=A then Exit;
      Term:=Copy(Window,A,J-A);
      if Term[Length(Term)] in ['0'..'9','.'] then Term:=Term+'bp';
      if not TryTeXLength(Term,Lengths,Edges[I],[loExpression]) then Exit;
      Edges[I]:=Edges[I]*FPointPixels;
    end;
    if Viewport then begin Edges[2]:=PW-Edges[2]; Edges[3]:=PH-Edges[3]; end;
    W:=PW-Edges[0]-Edges[2]; H:=PH-Edges[1]-Edges[3];
    if (W<=0) or (H<=0) then Exit;
    Frame:=TDraftBox.Create; Frame.ClipChildren:=Clip;
    Frame.MeasureWidth(W); Frame.H:=Round(H); Frame.Baseline:=Frame.H;
    Frame.HasInkMetric:=True; Frame.InkAbove:=Frame.H;
    Picture.X:=-Round(Edges[0]); Picture.Y:=-Round(Edges[3]);
    Frame.Children.Add(Picture); Result:=Frame;
  end;
  procedure LayoutImage;
  begin
    PW:=Image.NaturalWidth*FPointPixels; PH:=Image.NaturalHeight*FPointPixels;
    if (PW<=0) or (PH<=0) then begin PW:=Max(1.0,Min(FMathWidth,MeasureEm(Size)*12)); PH:=PW*2/3; end;
    PW:=Min(65535.0,PW); PH:=Min(65535.0,PH);
    Picture.MeasureWidth(PW); Picture.H:=Max(1,Round(PH)); Picture.Baseline:=Picture.H;
    if Window<>'' then Crop;
    if Options<>'' then TransformBox(Result,Size,'includegraphics',Options,Origin);
  end;
begin
  P:=1; ReadTeXCommand(Node.Text,P); Clip:=Copy(Node.Text,P,1)='*'; if Clip then Inc(P);
  Options:=ReadTeXGroup(Node.Text,P,'[',']'); FileName:=ReadTeXGroup(Node.Text,P,'{','}');
  Page:=1; Window:=''; Origin:=''; Viewport:=False; P:=1;
  while P<=Length(Options) do begin
    SplitTeXOption(NextTeXListItem(Options,P),Name,Value);
    case Name of
      'page':Page:=StrToIntDef(Value,1);
      'origin':begin Origin:=Value; if Origin='' then Origin:='c'; end;
      'clip':Clip:=Value<>'false';
      'trim','viewport':begin Window:=Value; Viewport:=Name='viewport'; end;
    end;
  end;
  Asset:=GraphicKey(FileName,Directory,HeadingContext,False,Path);
  Key:=Asset; if Asset<>'' then Key:=Asset+'figure:'+IntToStr(Page);
  Picture:=TDraftBox.Create; Result:=Picture; Picture.Shape:=10; Picture.Size:=Size;
  Picture.Text:=FileName; Picture.FontName:=FDefaultFont;
  Image:=CachedImage(Key); Fresh:=Image=nil;
  if Fresh then Image:=TDraftImage.Create;
  Picture.Art.Image:=Image;
  if SameText(ExtractFileExt(Path),'.pdf') then begin
    if Fresh then begin
      Doc:=ImageDocument(Asset,Path);
      if (Doc<>nil) and (Page>0) and (Page<=VectorPageCount(Doc)) and
        Doc.PageSize(Page,PW,PH) and (PW>0) and (PH>0) then begin
        Image.NaturalWidth:=PW*72.27/72; Image.NaturalHeight:=PH*72.27/72;
        Image.Surface.SetVector(Doc,Page);
      end;
    end;
  end else if Fresh and (Path<>'') then
    try
      Image.Raster:=TFigureRaster.Create(Path,Image.Picture,Image.Surface);
      Image.NaturalWidth:=Image.Raster.NaturalWidth;
      Image.NaturalHeight:=Image.Raster.NaturalHeight;
    except { Keep the editable placeholder for missing or malformed images. } end;
  LayoutImage;
  if Image.Raster<>nil then Image.Raster.Prepare(Picture.W,Picture.H,False);
  if Fresh and ((Image.Raster<>nil) or (Image.Surface.VectorDocument<>nil)) then CacheImage(Key,Image);
  Result.ID:=Node.ID; Result.Size:=Size; Result.InlineFlow:=True;
  Result.SetAtomicStops(UTF8Length(Node.Text));
end;
