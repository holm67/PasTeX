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
function TParagraphDraft.TableBox(Node:TMathNode; Size:Integer):TDraftBox;
var Model:TTeXTable; Details:TTableRuleStyle; D:TParagraphDraft; Row,Cell:TMathNode; CellBox,CellFrame:TDraftBox;
    I,J,K,N,Pad,X,Y,TargetWidth,Rule,Top,Bottom,Extra,RuleWidth,RuleGap,StrutAbove,StrutBelow,BoundaryStyle,BoundaryWidth,OrderIndex,LeftPad,RightPad,OwnerRow,OwnerCol,SpanWidth,SpanHeight,Pass,FlexCount,FlexWidth,TotalWidth:Integer;
    Widths,Heights,Above,RowSkips,RowTops,BoundaryPads:array of Integer; Cells:TObjectList; Em,Points,BaseSkip,Stretch:Double; Settings,Skip:string;
    Order:TTableRowOrder; Caption:Boolean; Span:TTableSpan; Alignment,Material,OddColor,EvenColor,ColorName,ColorModel,Command:string; ReplacePadding:Boolean;
    ColorPosition,StripeStart:Integer; Background:TColor;
  function Pixels(Metric:TBoxMetric):Integer;
  begin Result:=EnsureRange(Round(Points*FStyles.BoxPoints(Metric,Macros)),0,10000); end;
  function ColorDirective(const Source,Name:string; out Color:TColor):Boolean;
  var P:Integer; Cmd,Model,Value:string;
  begin
    Result:=False; P:=1;
    while NextTeXCommand(Source,P,Cmd) do begin
      if Cmd<>Name then Continue;
      Model:=ReadTeXGroup(Source,P,'[',']'); Value:=ReadTeXGroup(Source,P,'{','}');
      Color:=DocumentColor(Value,Model,Settings); Result:=True;
    end;
  end;
  procedure Line(X1,Y1,X2,Y2,Count:Integer; Stroke:Integer=0);
  var L:Integer;
  begin
    for L:=1 to Count do begin
      N:=Length(Result.Lines); SetLength(Result.Lines,N+1);
      Result.Lines[N].A:=Point(X1,Y1); Result.Lines[N].B:=Point(X2,Y2);
      Result.Lines[N].Width:=Stroke;
      if X1=X2 then begin Inc(X1,RuleGap); Inc(X2,RuleGap); end else begin Inc(Y1,RuleGap); Inc(Y2,RuleGap); end;
    end;
  end;
begin
  Result:=TDraftBox.Create; Result.Shape:=9; Result.ID:=Node.ID; Result.Size:=Size;
  Model:=TTeXTable.Create; Cells:=TObjectList.Create(True); D:=TParagraphDraft.Create;
  try
    InheritDraft(D);
    if not Model.Load(Node.TeX) then Exit;
    Em:=MeasureEm(Size); Points:=FPointPixels;
    Settings:=HeadingContext+Copy(FSource,1,MathSourceOffset(Node)-Length(Node.Prefix));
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
        ApplyTextStyle(D.TextStyleSeed,Model.ColumnBefore(J,I),Directory);
        if J<Row.Children.Count then Cell:=TMathNode(Row.Children[J]) else Cell:=nil;
        { l/c/r cells have their natural width; only p/m/b columns wrap. }
        TargetWidth:=100000;
        if (Alignment='X') and (Pass>0) then TargetWidth:=FlexWidth;
        if Caption then TargetWidth:=FMathWidth;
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
        if (Cell<>nil) and (Trim(Copy(Cell.TeX,1,Length(Cell.TeX)-Length(Cell.Suffix)))='') and
          (CellBox.Children.Count>0) then begin
          TDraftBox(CellBox.Children[0]).Shape:=3; TDraftBox(CellBox.Children[0]).W:=16;
        end;
        Cells.Add(CellBox);
        if not Caption and not Row.Hidden and (Span.Columns=1) then Widths[J]:=Max(Widths[J],CellBox.W+LeftPad+RightPad);
        if Abs(Span.Rows)>1 then begin
          Heights[I]:=Max(Heights[I],StrutBelow); Above[I]:=Max(Above[I],StrutAbove); Continue;
        end;
        Heights[I]:=Max(Heights[I],Max(StrutBelow,CellBox.H-CellBox.Baseline));
        Above[I]:=Max(Above[I],Max(StrutAbove,CellBox.Baseline));
      end;
      { Positive \\[skip] extends the strut depth, rather than adding space
        below a cell whose contents already extend farther down. }
      Heights[I]:=Max(Heights[I],StrutBelow+Max(0,RowSkips[I]));
    end;
    end;
    for I:=0 to Model.Rows.Count-1 do for J:=0 to Model.Columns.Count-1 do begin
      Span:=Model.CellSpan(I,J); if Span.Columns<=1 then Continue;
      SpanWidth:=0; for K:=J to Min(High(Widths),J+Span.Columns-1) do Inc(SpanWidth,Widths[K]);
      K:=Min(High(Widths),J+Span.Columns-1);
      Inc(Widths[K],Max(0,TDraftBox(Cells[I*Model.Columns.Count+J]).W+BoundaryPads[J]+BoundaryPads[K+1]-SpanWidth));
    end;
    Result.W:=0; for J:=0 to High(Widths) do Inc(Result.W,Widths[J]); Y:=0;
    Order:=Model.VisualRows; Cells.OwnsObjects:=False;
    for OrderIndex:=0 to Length(Order) do begin
      if OrderIndex<Length(Order) then I:=Order[OrderIndex]
      else if Length(Order)>0 then I:=Order[High(Order)]+1 else I:=Node.Children.Count;
      Caption:=(I<Model.Rows.Count) and TTableRow(Model.Rows[I]).Caption;
      Details:=Model.RuleStyle(I);
      if Details.Gap<>'' then Inc(Y,DraftDimension(Details.Gap,Em,FMathWidth,0,Points));
      BoundaryStyle:=Model.HorizontalStyle(I); BoundaryWidth:=RuleWidth;
      if BoundaryStyle>=3 then begin
        case BoundaryStyle of
          3,5:BoundaryWidth:=Pixels(lmHeavyRuleWidth);
          6:BoundaryWidth:=Pixels(lmMidRuleWidth);
          else BoundaryWidth:=Pixels(lmLightRuleWidth);
        end;
        if Details.Width<>'' then
          BoundaryWidth:=DraftDimension(Details.Width,Em,FMathWidth,BoundaryWidth,Points);
        if Details.Above<>'' then Inc(Y,DraftDimension(Details.Above,Em,FMathWidth,0,Points))
        else if I>0 then Inc(Y,Pixels(lmAboveRuleSep));
      end;
      Rule:=0; X:=0;
      for J:=0 to High(Widths) do begin
        K:=Model.HorizontalLine(I,J); Line(X,Y,X+Widths[J],Y,K,BoundaryWidth); Rule:=Max(Rule,K); Inc(X,Widths[J]);
      end;
      if Rule>0 then Inc(Y,BoundaryWidth+Max(0,Rule-1)*RuleGap);
      if Details.Below<>'' then Inc(Y,DraftDimension(Details.Below,Em,FMathWidth,0,Points))
      else if BoundaryStyle>=3 then Inc(Y,Pixels(lmBelowRuleSep));
      if OrderIndex=Length(Order) then Break;
      X:=0; RowTops[I]:=Y;
      for J:=0 to High(Widths) do begin
        if Caption and (J>0) then Continue;
        OwnerRow:=I; OwnerCol:=J;
        if Model.CellOwner(OwnerRow,OwnerCol) then begin Inc(X,Widths[J]); Continue; end;
        Span:=Model.CellSpan(I,J); Alignment:=Model.ColumnAlignment(J,I);
        SpanWidth:=0; for K:=J to Min(High(Widths),J+Span.Columns-1) do Inc(SpanWidth,Widths[K]);
        CellBox:=TDraftBox(Cells[I*Model.Columns.Count+J]); Cells[I*Model.Columns.Count+J]:=nil;
        LeftPad:=BoundaryPads[J]; RightPad:=BoundaryPads[Min(High(BoundaryPads),J+Span.Columns)];
        CellBox.X:=LeftPad; CellBox.Y:=Above[I]-CellBox.Baseline;
        if Copy(Alignment,1,1)='c' then Inc(CellBox.X,(SpanWidth-LeftPad-RightPad-CellBox.W) div 2)
        else if Copy(Alignment,1,1)='r' then Inc(CellBox.X,SpanWidth-LeftPad-RightPad-CellBox.W);
        CellFrame:=TDraftBox.Create; CellFrame.ID:=CellBox.ID; CellBox.ID:=-1;
        CellFrame.X:=X; CellFrame.Y:=Y; CellFrame.W:=SpanWidth; CellFrame.H:=Above[I]+Heights[I]; CellFrame.Baseline:=Above[I];
        Background:=clNone; ColorDirective(Model.ColumnBefore(J,I),'columncolor',Background);
        ColorName:=TTableRow(Model.Rows[I]).Color; ColorModel:=TTableRow(Model.Rows[I]).ColorModel;
        if (ColorName='') and (I+1>=StripeStart) then begin
          if Odd(I+1) then ColorName:=OddColor else ColorName:=EvenColor; ColorModel:='';
        end;
        if ColorName<>'' then Background:=DocumentColor(ColorName,ColorModel,Settings);
        ColorDirective(Model.CellContent(I,J),'cellcolor',Background);
        if Background<>clNone then begin CellFrame.Shape:=9; CellFrame.FillColor:=Background; end;
        CellFrame.Row:=I; CellFrame.Col:=J; CellFrame.Children.Add(CellBox); Result.Children.Add(CellFrame); Inc(X,Widths[J]);
        if Caption then begin
          CellFrame.W:=Result.W; CellBox.X:=(Result.W-FMathWidth) div 2;
        end;
      end;
      Extra:=Min(0,RowSkips[I]);
      X:=0;
      for J:=0 to High(Widths)+1 do if not Caption then begin
        Line(X,Y,X,Y+Above[I]+Heights[I]+Extra,Model.VerticalLine(I,J));
        if J<Length(Widths) then Inc(X,Widths[J]);
      end;
      Inc(Y,Above[I]+Heights[I]+Extra);
    end;
    for I:=0 to Result.Children.Count-1 do begin
      CellFrame:=TDraftBox(Result.Children[I]); Span:=Model.CellSpan(CellFrame.Row,CellFrame.Col);
      if Abs(Span.Rows)<=1 then Continue;
      Top:=CellFrame.Row; Bottom:=Top+Span.Rows-1;
      if Span.Rows<0 then begin Bottom:=Top; Inc(Top,Span.Rows+1); end;
      Top:=Max(0,Top); Bottom:=Min(High(Heights),Bottom);
      SpanHeight:=RowTops[Bottom]+Above[Bottom]+Heights[Bottom]-RowTops[Top];
      CellFrame.Y:=RowTops[Top]; CellFrame.H:=SpanHeight; CellBox:=TDraftBox(CellFrame.Children[0]);
      CellBox.Y:=(SpanHeight-CellBox.H) div 2;
      if Span.Vertical='t' then CellBox.Y:=Above[Top]-CellBox.Baseline
      else if Span.Vertical='b' then CellBox.Y:=SpanHeight-Heights[Bottom]-(CellBox.H-CellBox.Baseline);
      Dec(CellBox.Y,DraftDimension(Span.Offset,Em,FMathWidth,0,Points));
    end;
    Result.H:=Y; Result.Baseline:=Y div 2+Round(Em*0.25); X:=0;

  finally D.Free; Cells.OwnsObjects:=True; Cells.Free; Model.Free; end;
end;
function RasterDPI(Stream:TStream):TPoint;
var Header:array[0..17] of Byte; N,Kind:Cardinal; X,Y:Double;
begin
  { LCL drops the physical resolution when converting to a widget bitmap. }
  Result:=Point(72,72);
  if Stream.Read(Header,SizeOf(Header))<>SizeOf(Header) then Exit;
  if (Header[0]=$FF) and (Header[1]=$D8) and (Header[2]=$FF) and (Header[3]=$E0) and
    CompareMem(@Header[6],PChar('JFIF'),5) and (Header[13] in [1,2]) then begin
    X:=Header[14]*256+Header[15]; Y:=Header[16]*256+Header[17];
    if Header[13]=2 then begin X:=X*2.54; Y:=Y*2.54; end;
  end else if (Header[0]=$89) and CompareMem(@Header[1],PChar('PNG'),3) then begin
    Stream.Position:=8;
    repeat
      if Stream.Position+12>Stream.Size then Exit;
      N:=BEtoN(Stream.ReadDWord); Kind:=BEtoN(Stream.ReadDWord);
      if (N>Stream.Size-Stream.Position-4) or (Kind=$49444154) then Exit;  { IDAT }
      if (Kind=$70485973) and (N=9) then Break;  { pHYs }
      Stream.Seek(Int64(N)+4,soCurrent);
    until False;
    X:=BEtoN(Stream.ReadDWord)*0.0254; Y:=BEtoN(Stream.ReadDWord)*0.0254;
    if Stream.ReadByte<>1 then Exit;
  end else Exit;
  if (X>=1) and (Y>=1) then Result:=Point(Round(X),Round(Y));
end;
function RasterScale(Width,Height,SourceWidth,SourceHeight:Integer):Double;
begin
  Result:=Min(1,Max(Max(128,Width*2)/SourceWidth,Max(128,Height*2)/SourceHeight));
  Result:=Min(Result,Sqrt(1000000/(Double(SourceWidth)*SourceHeight)));
end;
procedure BoundFigureRaster(Picture:TPicture; Width,Height:Integer);
var Source,Target:TLazIntfImage; PNG:TPortableNetworkGraphic; Scale,FX,FY,TX,TY:Double;
    W,H,X,Y,X0,X1,Y0,Y1:Integer; C00,C10,C01,C11,C:TFPColor;
  function Blend(A,B,C,D:Word):Word;
  begin Result:=Round((A*(1-TX)+B*TX)*(1-TY)+(C*(1-TX)+D*TX)*TY); end;
begin
  if not (Picture.Graphic is TRasterImage) or (Picture.Width<=0) or (Picture.Height<=0) then Exit;
  Scale:=RasterScale(Width,Height,Picture.Width,Picture.Height);
  if Scale>=0.99 then Exit;
  W:=Max(1,Round(Picture.Width*Scale)); H:=Max(1,Round(Picture.Height*Scale));
  Source:=TRasterImage(Picture.Graphic).CreateIntfImage; Target:=TLazIntfImage.Create(0,0); PNG:=TPortableNetworkGraphic.Create;
  try
    Target.DataDescription:=Source.DataDescription; Target.SetSize(W,H);
    for Y:=0 to H-1 do begin
      FY:=Max(0,(Y+0.5)*Source.Height/H-0.5); Y0:=Min(Source.Height-1,Floor(FY)); Y1:=Min(Source.Height-1,Y0+1); TY:=FY-Y0;
      for X:=0 to W-1 do begin
        FX:=Max(0,(X+0.5)*Source.Width/W-0.5); X0:=Min(Source.Width-1,Floor(FX)); X1:=Min(Source.Width-1,X0+1); TX:=FX-X0;
        C00:=Source.Colors[X0,Y0]; C10:=Source.Colors[X1,Y0]; C01:=Source.Colors[X0,Y1]; C11:=Source.Colors[X1,Y1];
        C.Red:=Blend(C00.Red,C10.Red,C01.Red,C11.Red); C.Green:=Blend(C00.Green,C10.Green,C01.Green,C11.Green);
        C.Blue:=Blend(C00.Blue,C10.Blue,C01.Blue,C11.Blue); C.Alpha:=Blend(C00.Alpha,C10.Alpha,C01.Alpha,C11.Alpha); Target.Colors[X,Y]:=C;
      end;
    end;
    PNG.LoadFromIntfImage(Target); Picture.Assign(PNG);
  finally PNG.Free; Target.Free; Source.Free; end;
end;
function TParagraphDraft.ImageDocument(const Key,Path:string):IVectorDocument;
var I:Integer;
begin
  if Key='' then Exit(nil);
  if FImages<>nil then for I:=0 to FImages.Count-1 do
    if Pos(Key,FImages[I])=1 then Exit(TDraftImage(FImages.Objects[I]).Surface.VectorDocument);
  Result:=OpenVectorDocument(Path);
end;
function TParagraphDraft.CachedImage(const Key:string):TDraftImage;
var I:Integer;
begin
  if (FImages=nil) or (Key='') then Exit(nil);
  I:=FImages.IndexOf(Key);
  if I<0 then Exit(nil);
  Result:=TDraftImage(FImages.Objects[I]); Result.Retain;
end;
procedure TParagraphDraft.CacheImage(const Key:string; Image:TDraftImage);
const Limit=4;
var I:Integer; Old:TDraftImage;
begin
  if Key='' then Exit;
  if FImages=nil then begin FImages:=TStringList.Create; FImages.CaseSensitive:=True; end;
  { Detached layouts retain their own references. Evict only unused images. }
  if FImages.Count>=Limit then for I:=0 to FImages.Count-1 do begin
    Old:=TDraftImage(FImages.Objects[I]);
    if Old.References=1 then begin FImages.Delete(I); Old.Release; Break; end;
  end;
  if FImages.Count<Limit then begin FImages.AddObject(Key,Image); Image.Retain; end;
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
var P,I,TargetW,TargetH:Integer; FileName,Path,Code,Command,Key:string;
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
    Doc:=ImageDocument(Key,Path);
    Pages:=PDFPageNumbers(Values.Values['pages'],VectorPageCount(Doc));
    if Length(Pages)=0 then begin
      { Keep the command addressable when the file, reader or selected page is unavailable. }
      Page:=Leaf('PDF: '+FileName,-1,Size,0);
      Frame:=TDraftBox.Create; Frame.ID:=Node.ID; Frame.CharCount:=Result.CharCount;
      Frame.W:=Result.W; Frame.H:=Max(36,Page.H+12); Frame.Color:=clGray;
      Frame.SetFrame(1); Frame.ClipChildren:=True; Frame.Children.Add(Page);
      Page.X:=Max(6,(Frame.W-Page.W) div 2); Page.Y:=(Frame.H-Page.H) div 2;
      Frame.Baseline:=Page.Y+Page.Baseline; Result.Children.Add(Frame);
      Result.H:=Frame.H; Result.Baseline:=Frame.Baseline; Exit;
    end;
    DocumentPaperSize(HeadingContext,PaperW,PaperH);
    if Values.Values['landscape']='true' then begin Ratio:=PaperW; PaperW:=PaperH; PaperH:=Ratio; end;
    Scale:=GraphicScale(Values.Values['scale']);
    for I:=0 to High(Pages) do begin
      PW:=PaperW*72/72.27; PH:=PaperH*72/72.27;
      if (Pages[I]>0) and (not Doc.PageSize(Pages[I],PW,PH) or (PW<=0) or (PH<=0)) then begin
        PW:=PaperW*72/72.27; PH:=PaperH*72/72.27;
      end;
      TargetW:=FMathWidth; TargetH:=Max(1,Round(TargetW*PaperH/PaperW));
      if Values.Values['fitpaper']='true' then TargetH:=Max(1,Round(TargetW*PH/PW));
      Frame:=TDraftBox.Create; Frame.W:=TargetW; Frame.H:=TargetH; Frame.Y:=Result.H;
      Frame.ID:=Node.ID; Frame.CharCount:=Result.CharCount;
      Frame.Color:=clGray; Frame.SetFrame(Ord(not HideEditingMarks));
      if Pages[I]>0 then begin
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
    Result.Baseline:=Result.H;
  finally Values.Free; end;
end;
function TParagraphDraft.FigureBox(Node:TMathNode; Size:Integer):TDraftBox;
var P,Page,W,H:Integer; Options,FileName,Path,Key,Asset:string; Values:TStringList;
    Doc:IVectorDocument; PW,PH,Em,Scale:Double; Image:TDraftImage;
  procedure SizeImage;
  var X,Y:Integer; HeightKey:string;
  begin
    Scale:=GraphicScale(Values.Values['scale']);
    HeightKey:=Values.Values['height'];
    if HeightKey='' then HeightKey:=Values.Values['totalheight'];
    X:=DraftDimension(Values.Values['width'],Em,FMathWidth,-1,FPointPixels);
    Y:=DraftDimension(HeightKey,Em,FMathWidth,-1,FPointPixels);
    if (X>=0) and (Y>=0) and not SameText(Values.Values['keepaspectratio'],'true') then begin
      W:=X; H:=Y; Exit;
    end;
    if X>=0 then Scale:=X/PW;
    if Y>=0 then begin
      if X<0 then Scale:=Y/PH else Scale:=Min(Scale,Y/PH);
    end;
    W:=Round(EnsureRange(PW*Scale,0.0,10000.0)); H:=Round(EnsureRange(PH*Scale,0.0,10000.0));
  end;
  procedure LoadRaster;
  var Stream:TFileStream; DPI,Pixels:TPoint; Ext:string; Ratio:Double; Factor:TJPEGScale;
  begin
    Stream:=TFileStream.Create(Path,fmOpenRead or fmShareDenyNone);
    try
      DPI:=RasterDPI(Stream); Stream.Position:=0; Ext:=LowerCase(ExtractFileExt(Path));
      if (Ext='.jpg') or (Ext='.jpeg') then begin
        Pixels:=TFPReaderJPEG.ImageSize(Stream); Stream.Position:=0;
        if (Pixels.X<=0) or (Pixels.Y<=0) then Exit;
        PW:=Pixels.X*FPointPixels*72.27/DPI.X; PH:=Pixels.Y*FPointPixels*72.27/DPI.Y;
        SizeImage;
        Ratio:=RasterScale(W,H,Pixels.X,Pixels.Y); Factor:=jsFullSize;
        while (Factor<jsEighth) and (Ratio<=0.5) do begin Inc(Factor); Ratio:=Ratio*2; end;
        Image.Picture.Jpeg.Scale:=Factor; Image.Picture.Jpeg.LoadFromStream(Stream);
      end else begin
        Image.Picture.LoadFromStreamWithFileExt(Stream,Ext);
        PW:=Image.Picture.Width*FPointPixels*72.27/DPI.X;
        PH:=Image.Picture.Height*FPointPixels*72.27/DPI.Y;
      end;
    finally Stream.Free; end;
  end;
begin
  Result:=TDraftBox.Create; Result.Shape:=10; Result.ID:=Node.ID; Result.Size:=Size;
  P:=1; ReadTeXCommand(Node.Text,P); if (P<=Length(Node.Text)) and (Node.Text[P]='*') then Inc(P);
  Options:=ReadTeXGroup(Node.Text,P,'[',']'); FileName:=ReadTeXGroup(Node.Text,P,'{','}');
  Asset:=GraphicKey(FileName,Directory,HeadingContext,False,Path); Em:=MeasureEm(Size);
  if Asset<>'' then Key:=Asset+Options+'|'+IntToStr(FMathWidth)+'|'+IntToStr(FLineWidth)+'|'+FloatToStr(Em)
  else Key:='';
  Image:=CachedImage(Key);
  if Image=nil then begin
    Image:=TDraftImage.Create; Result.Art.Image:=Image;
    PW:=Max(1.0,Min(FMathWidth,Em*12)); PH:=PW*2/3;
    Values:=TStringList.Create;
    try
      ReadGraphicOptions(Values,Options);
      if SameText(ExtractFileExt(Path),'.pdf') then begin
        Doc:=ImageDocument(Asset,Path); Page:=StrToIntDef(Values.Values['page'],1);
        if (Doc<>nil) and (Page>0) and (Page<=VectorPageCount(Doc)) and
          Doc.PageSize(Page,PW,PH) and (PW>0) and (PH>0) then begin
          PW:=PW*FPointPixels*72.27/72; PH:=PH*FPointPixels*72.27/72;
          Image.Surface.SetVector(Doc,Page);
        end;
      end else if Path<>'' then
        try LoadRaster; except Image.Picture.Clear; end;
      if (PW<=0) or (PH<=0) then begin PW:=Max(1.0,Em*12); PH:=PW*2/3; end;
      SizeImage;
    finally Values.Free; end;
    if Image.Surface.VectorDocument=nil then BoundFigureRaster(Image.Picture,W,H);
    Image.Width:=W; Image.Height:=H;
    if (Image.Picture.Width>0) or (Image.Surface.VectorDocument<>nil) then CacheImage(Key,Image);
  end else Result.Art.Image:=Image;
  Result.W:=Image.Width; Result.H:=Image.Height; Result.Baseline:=Result.H;
  Result.Text:=FileName; Result.FontName:=FDefaultFont;
  Result.SetAtomicStops(UTF8Length(Node.Text));
end;
