{ SPDX-License-Identifier: GPL-3.0-or-later }
function TParagraphDraft.HorizontalBox(Field:TMathNode; ScriptSize:Boolean):TDraftBox;
var Draft:TParagraphDraft;
begin
  Draft:=TParagraphDraft.Create;
  try
    InheritDraft(Draft); Draft.HideEnvironmentCaptions:=True;
    Draft.ShowSourceControls:=False; Draft.HboxLayout:=True;
    if ScriptSize and (FMathSize.Level>0) then Draft.TextStyleSeed.Points:=FMathSize.Requested[FMathSize.Level];
    Draft.Layout(FCanvas,Field,FMathWidth+20,True,FMathBaseSize,nil,FSource,FScale,MeasureEm(FMathBaseSize));
    Result:=Draft.DetachContent(-1);
  finally Draft.Free; end;
end;

function TParagraphDraft.BarBox(Body:TDraftBox; ID:Integer; Overline,InText:Boolean):TDraftBox;
var Stroke,Above,Below:Double; Rule:TDraftBox; Sizes:TTeXMathSize;
begin
  Result:=TMeasuredMathBox.Create;
  Result.Children.Add(Body); Result.ID:=ID; Result.MeasureWidth(Body.NaturalWidth);
  if InText and (FTextStyle.Points>0) and (Abs(FTextStyle.Points-FMathSize.Base)>0.0001) then begin
    Sizes:=FMathSize; SetMathSizes(Sizes,FTextStyle.Points,Directory,Macros);
    Sizes.Level:=0;
    Stroke:=TeXFontMetric(Sizes.ExtensionFont).Dimension(8,0.04)*Sizes.ExtensionPoints*FPointPixels;
  end else Stroke:=ExtensionParameter(8,0.04);
  { TeX places the rule three rule widths from the content and leaves one
    further width outside it. Keep the measured box independent of raster rounding. }
  Above:=MathExtent(Body,True); Below:=MathExtent(Body,False);
  Rule:=TDraftBox.Create; Result.Children.Add(Rule); Rule.Shape:=22;
  Rule.W:=Body.W; Rule.H:=Max(1,Round(Stroke)); Rule.Color:=FDefaultColor;
  if Overline then Above+=5*Stroke else Below+=5*Stroke;
  TMeasuredMathBox(Result).MeasureVertical(Above,Below);
  Result.Baseline:=Max(Round(Above),Body.Baseline);
  Body.Y:=Result.Baseline-Body.Baseline;
  if Overline then Rule.Y:=Result.Baseline-Round(Above-Stroke)
  else Rule.Y:=Result.Baseline+Round(Below-2*Stroke);
  Result.H:=Max(Body.Y+Body.H,Max(Rule.Y+Rule.H,Result.Baseline+Round(Below)));
end;

procedure DistributeBoxGlue(Body:TDraftBox; Delta:Double; Vertical:Boolean);
var Total:array[TGlueOrder] of Double; I,J:Integer; B:TDraftBox;
    Ratio,Applied,Weight:Double; Order,Level:TGlueOrder;
  procedure ReadGlue;
  begin
    B:=TDraftBox(Body.Children[I]);
    Weight:=0;
    if Vertical<>B.VerticalAdjustment then Exit;
    if not Vertical and (B.MathGlues<>nil) then Exit;
    if Delta<0 then begin Level:=B.ShrinkOrder; Weight:=B.GlueShrink; end
    else begin Level:=B.StretchOrder; Weight:=B.GlueStretch; end;
  end;
begin
  { hpack and vpackage select the highest nonzero order. Only finite
    shrink has a limit. Round cumulative glue at each device position. }
  if Delta=0 then Exit;
  FillChar(Total,SizeOf(Total),0); Level:=goNormal;
  for I:=0 to Body.Children.Count-1 do begin
    ReadGlue; Total[Level]+=Weight;
  end;
  Order:=High(Order);
  while (Order>goNormal) and (Total[Order]=0) do Dec(Order);
  if Total[Order]=0 then Exit;
  Ratio:=Delta/Total[Order]; Applied:=0;
  if (Delta<0) and (Order=goNormal) and (Ratio< -1) then Ratio:=-1;
  for I:=0 to Body.Children.Count-1 do begin
    ReadGlue;
    if Vertical then Inc(B.Y,Round(Applied)) else Inc(B.X,Round(Applied));
    if (Level<>Order) or (Weight=0) then Continue;
    Weight:=EnsureRange(Applied+Weight*Ratio,-1E8,1E8);
    if not Vertical then begin
      Inc(B.W,Round(Weight)-Round(Applied));
      for J:=1 to High(B.Stops) do B.Stops[J]:=B.W;
    end;
    Applied:=Weight;
  end;
end;

function TParagraphDraft.NativeBox(Node:TMathNode; Size:Integer; Mode:TNativeBoxMode):TDraftBox;
var Info:TMacroInfo; Name,Align,Value,Pattern,Key:string; Content,Field:TMathNode; State:TMacroRegistry;
    Draft:TParagraphDraft; Body,Rule,Child:TDraftBox;
    I,J,Q,Count,Period,Start,Index,W,H,Depth,Lift,Pad,Stroke,NaturalW,Target,P:Integer; Points,RulePoints:Double;
    Segments:array of Integer; Entries:TDiagramOptions; Entry:TDiagramOption; Factor:Double; DrawFrame,OldMarks:Boolean;
  function HasMeasuredExtent(Box:TDraftBox):Boolean;
  var I:Integer;
  begin
    if (Box.Text<>'') and (Trim(Box.Text)='') and (Box.Shape=0) and (Box.Children.Count=0) then Exit(False);
    if Box.HasInkMetric then Exit((Box.InkAbove<>0) or (Box.InkBelow<>0));
    if (Box.Shape<>0) or (Trim(Box.Text)<>'') then Exit(True);
    for I:=0 to Box.Children.Count-1 do
      if HasMeasuredExtent(TDraftBox(Box.Children[I])) then Exit(True);
    Result:=False;
  end;
  procedure TextNodes(N:TMathNode);
  var I:Integer; Field:TMathNode; Name:string;
  begin
    { A text box may contain a real math list. Keep its math atoms and fonts;
      converting them to prose leaves MathBox with empty, unmeasurable atoms. }
    if N.Kind=mkFormula then Exit;
    if N.Kind=mkText then N.Kind:=mkProse;
    Name:=N.Text;
    if (N.Kind=mkCommand) and (N.Children.Count=1) and
      IsTextFormat(Copy(Name,2,MaxInt)) then begin
      Field:=TMathNode(N.Children.Extract(N.Children[0]));
      N.Kind:=mkGroup; N.Prefix:=N.Prefix+Name+Field.Prefix; N.Suffix:=Field.Suffix+N.Suffix; N.Text:='';
      N.AdoptChildren(Field);
      if Field.Text<>'' then N.Add(TMathNode.Create(mkProse,Field.Text)).ID:=Field.ID;
      Field.Free;
    end;
    for I:=0 to N.Children.Count-1 do TextNodes(TMathNode(N.Children[I]));
  end;
  function Argument(N:Integer):string;
  var Field:TMathNode; P:Integer;
  begin
    Result:='';
    if (Info.PreviewAdapter='savedbox') and (Node.Children.Count=0) and (N=0) then begin
      P:=1; ReadTeXCommand(Node.Text,P); Exit(ReadTeXArgument(Node.Text,P));
    end;
    if (Info.PreviewAdapter='space') and (Node.Children.Count=0) then begin
      P:=1; ReadTeXCommand(Node.Text,P); if Copy(Node.Text,P,1)='*' then Inc(P);
      Exit(ReadTeXGroup(Node.Text,P,'{','}'));
    end;
    if N>=Node.Children.Count then Exit; Field:=TMathNode(Node.Children[N]);
    if (Field.Kind=mkOptional) and (Field.Prefix='') then begin
      if Field.Text='\NoValue' then Exit(''); Exit(Field.Text);
    end;
    Result:=Field.TeX; Result:=Copy(Result,Length(Field.Prefix)+1,Length(Result)-Length(Field.Prefix)-Length(Field.Suffix));
  end;
  function Dim(const Text:string; Default:Integer=0):Integer;
  begin
    Result:=BoxDimension(Text,Body,Size,FMathWidth,Default,Name='parbox');
  end;
  function MeasuredContent:TDraftBox;
  var OldDisplay,OldCramped:Boolean; Level,FontSize:Integer; Style,Sides:string; Row:TMathNode;
  begin
    if (Mode<>nbMath) or (Info.PreviewAdapter='overlap') then begin
      { Within \text the math parser supplies text atoms. In the body the
        paragraph parser supplies prose, including nested style changes. }
      if (Mode=nbText) and (Field.Children.Count=1)
        and (TMathNode(Field.Children[0]).Kind=mkRow) then
        Exit(TextBox(Field,Size));
      Exit(HorizontalBox(Field,Mode<>nbMath));
    end;
    Level:=FMathSize.Level; OldDisplay:=FDisplayMath; OldCramped:=FCramped;
    try
      { mathpalette selects the current size in its uncramped style. }
      FCramped:=Pos('cramped',Name)=1;
      if (Name='smashoperator') and (Field.Children.Count=1) then begin
        FMathSize.Level:=0; FDisplayMath:=True; FCramped:=True;
        Row:=TMathNode(Field.Children[0]); Sides:=Argument(0);
        if Sides='' then Sides:='lr';
        if Row.Kind=mkRow then Exit(SequenceBox(Row,0,Row.Children.Count-1,MathFontSize(0),False,Sides));
      end else if (Info.PreviewAdapter='mathbox') and (Node.Children.Count=2) then begin
        Style:=Trim(Argument(0));
        if Style<>'' then begin
          FDisplayMath:=Style='\displaystyle';
          case Style of
            '\displaystyle','\textstyle':FMathSize.Level:=0;
            '\scriptstyle':FMathSize.Level:=1;
            '\scriptscriptstyle':FMathSize.Level:=2;
          end;
        end;
      end;
      FontSize:=MathFontSize(FMathSize.Level);
      Result:=MathBox(Field,FontSize);
    finally FMathSize.Level:=Level; FDisplayMath:=OldDisplay; FCramped:=OldCramped; end;
  end;
  function MeasureBox:TDraftBox;
  var Above,Below,Advance:Double; Side:string; Phantom:Boolean;
  begin
    Result:=nil;
    Phantom:=Info.PreviewAdapter='phantom';
    Field:=TMathNode(Node.Children.Last);
    Inc(NativeBoxDepth); Body:=nil; OldMarks:=HideEditingMarks;
    try
      if Phantom then HideEditingMarks:=True;
      Body:=MeasuredContent;
      Above:=0; Below:=0; Advance:=Body.NaturalWidth;
      if HasMeasuredExtent(Body) then begin
        Above:=Max(0,MathExtent(Body,True)); Below:=Max(0,MathExtent(Body,False));
      end;
      if Name='vphantom' then Advance:=0
      else if Name='hphantom' then begin Above:=0; Below:=0; end
      else if Name='smash' then begin
        Side:='tb'; if Node.Children.Count>1 then Side:=Argument(0);
        if Pos('t',Side)>0 then Above:=0;
        if Pos('b',Side)>0 then Below:=0;
      end else if Name='mathmakebox' then begin
        if Argument(0)<>'' then Advance:=BoxDimension(Argument(0),Body,FMathBaseSize,FMathWidth,Body.W);
        Side:=Argument(1);
      end else case Copy(Name,Length(Name)-3,4) of
        'llap':begin Advance:=0; Side:='r'; end;
        'rlap':begin Advance:=0; Side:='l'; end;
        'clap':begin Advance:=0; Side:='c'; end;
      end;
      if (Mode=nbMath) and (Info.PreviewAdapter<>'overlap') and (Name<>'smashoperator') and
         ((Info.PreviewAdapter<>'mathbox') or (Node.Children.Count<>2) or (Argument(0)='')) then
        Result:=TMathChoiceBox.Create
      else Result:=TMeasuredMathBox.Create;
      Result.ID:=Node.ID; Result.MeasureWidth(Advance);
      TMeasuredMathBox(Result).MeasureVertical(Above,Below);
      Result.Baseline:=Round(Above); Result.H:=Result.Baseline+Round(Below);
      if not Phantom then begin
        if Side='r' then Body.X:=Round(Advance-Body.NaturalWidth)
        else if Side='c' then Body.X:=Round((Advance-Body.NaturalWidth)/2);
        Body.Y:=Result.Baseline-Body.Baseline;
        Result.Children.Add(Body); Body:=nil;
      end;
    finally HideEditingMarks:=OldMarks; Body.Free; Dec(NativeBoxDepth); end;
  end;
begin
  Result:=nil; if not ((Node.Kind in [mkCommand,mkTextCommand]) or ((Node.Kind=mkEnvironment) and (Node.Text='adjustbox'))) or (Macros=nil) or (NativeBoxDepth>=16) then Exit;
  P:=1;
  if Node.NativePackage and (Node.Children.Count=0) and Macros.ReadRegisterOutput(Node.Text,P,Value) and
    (P>Length(Node.Text)) then begin
    if Value='' then Exit(TDraftBox.Create);
    if Mode=nbMath then begin
      Content:=TMathNode.Create(mkText,Value); Content.ID:=-1;
      try Result:=MathBox(Content,Size); finally Content.Free; end;
    end else Result:=Leaf(Value,Node.ID,Size,0);
    Result.ID:=Node.ID; Result.SetAtomicStops(UTF8Length(Node.Text));
    Exit;
  end;
  P:=1; Name:=ReadTeXCommand(Node.Text,P); if Copy(Node.Text,P,1)='*' then Name:=Name+'*';
  if Node.Kind=mkEnvironment then Name:=Node.Text;
  Info:=Macros.Find(Name); if Info=nil then Exit;
  if Info.PreviewAdapter='diagbox' then Exit(DiagonalBox(Node,Size));
  if (Info.PreviewAdapter='metadata') or (Info.PreviewAdapter='directive') then begin
    if (Info.PreviewAdapter='metadata') and not HideEditingMarks then Exit(DefinitionBox(Node,Size,FMathWidth));
    Result:=TDraftBox.Create; Result.ID:=Node.ID; Exit;
  end;
  if Info.PreviewAdapter='savedbox' then begin
    State:=Macros.Clone; Inc(NativeBoxDepth);
    try
      State.ApplyDefinitions(Copy(FSource,1,Max(0,MathSourceOffset(Node)-Length(Node.Prefix))));
      Value:=State.SavedBox(Argument(0));
      if Value='' then Exit(DefinitionBox(Node,Size,FMathWidth));
      Content:=ParseParagraph(Value,State); Draft:=TParagraphDraft.Create;
      try
        InheritDraft(Draft); Draft.Macros:=State; Draft.HideEditingMarks:=True; Draft.HboxLayout:=True;
        Draft.Layout(FCanvas,Content,FMathWidth+20,True,FMathBaseSize,nil,Value,FScale,MeasureEm(FMathBaseSize));
        Result:=Draft.DetachContent(-1); ClearBoxIDs(Result); Result.ID:=Node.ID;
        Result.SetAtomicStops(UTF8Length(Node.Text));
      finally Draft.Free; Content.Free; end;
    finally Dec(NativeBoxDepth); State.Free; end;
    Exit;
  end;
  if Info.PreviewAdapter='strut' then begin
    if (Mode=nbMath) and (Info.PreviewName='mathstrut') then Result:=TMathChoiceBox.Create
    else Result:=TMeasuredMathBox.Create;
    Result.ID:=Node.ID;
    if Info.PreviewName='mathstrut' then begin
      Points:=MathPixels(Size);
      TMeasuredMathBox(Result).MeasureVertical(0.75*Points,0.25*Points);
    end else begin
      Points:=ClassBaseline(DocumentFontSize)*FPointPixels;
      TMeasuredMathBox(Result).MeasureVertical(0.7*Points,0.3*Points);
    end;
    Result.Baseline:=Result.InkAbove; Result.H:=Result.Baseline+Result.InkBelow;
    Exit;
  end;
  if (Info.PreviewAdapter='phantom') or (Info.PreviewAdapter='mathbox') or
     (Info.PreviewAdapter='measure') or (Info.PreviewAdapter='overlap') or
     (Info.PreviewAdapter='smash') then begin
    Name:=Info.PreviewName;
    if Node.Children.Count=0 then Exit;
    if Name='crampedsubstack' then Exit(ArrayBox(Node,Size,mgSubarray));
    Exit(MeasureBox);
  end;
  if Info.PreviewAdapter='stack' then begin
    if Node.Children.Count<2 then Exit;
    Field:=TMathNode(Node.Children[1]); Draft:=TParagraphDraft.Create; Inc(NativeBoxDepth);
    try
      InheritDraft(Draft); Draft.TableCellLayout:=False;
      if Name='thead' then ApplyTextStyle(Draft.TextStyleSeed,'\footnotesize',Directory);
      Draft.Layout(FCanvas,Field,65556,True,FMathBaseSize,nil,FSource,FScale,MeasureEm(FMathBaseSize));
      Result:=Draft.DetachContent(-1); Result.ID:=Node.ID; Result.Baseline:=Result.H div 2+Round(MeasureEm(Size)*0.25);
      Align:=Argument(0); if (Pos('l',Align)=0) and (Pos('r',Align)=0) then Align:=Align+'c';
      SetLength(Segments,Result.Children.Count);
      for I:=0 to Result.Children.Count-1 do begin Child:=TDraftBox(Result.Children[I]);
        W:=0; for J:=0 to Result.Children.Count-1 do begin Rule:=TDraftBox(Result.Children[J]);
          if Rule.Y+Rule.Baseline=Child.Y+Child.Baseline then W:=Max(W,Rule.X+Rule.W);
        end;
        Segments[I]:=W;
      end;
      for I:=0 to Result.Children.Count-1 do begin Child:=TDraftBox(Result.Children[I]);
        if Pos('r',Align)>0 then Inc(Child.X,Result.W-Segments[I]) else if Pos('c',Align)>0 then Inc(Child.X,(Result.W-Segments[I]) div 2);
      end;
      if (Pos('t',Align)>0) and (Result.Children.Count>0) then Result.Baseline:=TDraftBox(Result.Children[0]).Baseline
      else if Pos('b',Align)>0 then Result.Baseline:=LastBoxBaseline(Result);
    finally Dec(NativeBoxDepth); Draft.Free; end;
    Exit;
  end;
  if (Info.PreviewAdapter<>'box') and (Info.PreviewAdapter<>'space') and (Info.PreviewAdapter<>'symbol') and (Info.PreviewAdapter<>'adjustbox') and (Info.PreviewAdapter<>'colorbox') then Exit;
  Value:=Node.TeX; if Node.Kind=mkEnvironment then Value:='\'+Name+Copy(Value,Length(Node.Prefix)+1,MaxInt);
  if not PackagePreviewSupported(Info.PreviewAdapter,Info.PreviewName,Value) then Exit;
  Name:=Info.PreviewName; Points:=FPointPixels;
  NaturalW:=0; H:=0; Depth:=0; Segments:=nil; Body:=nil;
  if Info.PreviewAdapter='symbol' then begin
    Name:='pzd'; I:=0;
    if Info.PreviewName='Pisymbol' then begin Name:=Argument(0); I:=1; end;
    P:=StrToIntDef(Trim(Argument(I)),-1);
    if (P<0) or (P>255) then Exit;
    Index:=ChooseTeXGlyph('text-'+TeXPackageFont('U',Name,Directory)+'-'+IntToStr(P));
    if Index>=0 then Exit(MathGlyphBox(Index,Node.ID,Size,UTF8Length(Node.Text)));
    if Name<>'pzd' then Exit;
    if P in [172..211] then begin
      { The four circled number series use the same advance in Zapf Dingbats. }
      Result:=TDraftBox.Create; Result.ID:=Node.ID; Result.Size:=Size; Result.Color:=FDefaultColor;
      Result.Shape:=CircledNumberShape; Result.GlyphText:=IntToStr((P-172) mod 10+1);
      if P<192 then Result.FontName:='Latin Modern Roman' else Result.FontName:='Latin Modern Sans';
      if Odd((P-172) div 10) then Result.FillColor:=Result.Color;
      Factor:=MeasureEm(Size); Result.W:=Max(2,Round(0.788*Factor));
      Result.H:=Max(2,Round(0.719*Factor)); Result.Baseline:=Round(0.705*Factor);
      Result.PixelHeight:=Max(1,Round(0.64*Factor));
      if Length(Result.GlyphText)>1 then Result.PixelHeight:=Max(1,Round(0.52*Factor));
      Result.SetAtomicStops(UTF8Length(Node.Text));
    end else Result:=WidgetSymbolBox(Node,Size,TeXSymbolText('ding/'+IntToStr(P)),
        {$IFDEF MSWINDOWS}'Segoe UI Symbol'{$ELSE}'sans'{$ENDIF});
    Exit;
  end;
  if (FVerticalBox and (Name='hrule')) or (HboxLayout and (Name='vrule')) then
    Result:=TRunningRule.Create
  else Result:=TDraftBox.Create;
  Result.ID:=Node.ID; Result.Size:=Size; Result.Color:=FDefaultColor;
  Result.CharCount:=UTF8Length(Node.Text);
  if Info.PreviewAdapter='space' then begin
    Result.Shape:=7; Result.W:=0;
    if Name='indent' then Result.W:=Round(FTextStyle.Lengths.Width[llParIndent]*Points)
    else if Name<>'noindent' then Result.W:=Dim(Argument(0));
    Result.H:=0; Result.Baseline:=0; Result.Nonbreaking:=True;
    Result.SetAtomicStops(Result.CharCount);
    Exit;
  end;
  if (Name='rule') or (Name='hdashrule') or (Name='hrule') or (Name='vrule') then begin
    W:=0; H:=0; Lift:=0; Depth:=0;
    if (Name='hrule') or (Name='vrule') then begin
      W:=FMathWidth; H:=Max(1,Round(0.4*Points));
      if Name='vrule' then begin W:=H; H:=Round(MeasureEm(Size)*0.7); Depth:=Round(MeasureEm(Size)*0.3); end;
      if Result is TRunningRule then begin
        if Name='hrule' then begin W:=0; TRunningRule(Result).AutoWidth:=True; end
        else begin
          H:=0; Depth:=0;
          TRunningRule(Result).AutoHeight:=True; TRunningRule(Result).AutoDepth:=True;
        end;
      end;
      P:=1; ReadTeXCommand(Node.Text,P);
      while ReadTeXRuleDimension(Node.Text,P,Key,Value) do begin
        case Key of 'width':W:=Dim(Value,W); 'height':H:=Dim(Value,H); 'depth':Depth:=Dim(Value,Depth); end;
        if Result is TRunningRule then case Key of
          'width':TRunningRule(Result).AutoWidth:=False;
          'height':TRunningRule(Result).AutoHeight:=False;
          'depth':TRunningRule(Result).AutoDepth:=False;
        end;
      end;
      Lift:=-Depth; Inc(H,Depth);
    end else if Name='hdashrule' then begin
      W:=Dim(Argument(2)); H:=Max(0,Dim(Argument(3))); Lift:=Dim(Argument(0));
    end else begin W:=Dim(Argument(1)); H:=Max(0,Dim(Argument(2))); Lift:=Dim(Argument(0)); end;
    Result.W:=Max(0,W); Result.Baseline:=Max(0,H+Lift); Result.H:=Result.Baseline+Max(0,-Lift);
    Pattern:=''; if Name='hdashrule' then Pattern:=Trim(Argument(4));
    if Pattern<>'' then begin
      P:=1; Period:=0;
      while (P<=Length(Pattern)) and (Length(Segments)<64) do begin
        SkipTeXSpace(Pattern,P); Q:=P;
        while (P<=Length(Pattern)) and not (Pattern[P] in [' ',#9,#10,#13]) do Inc(P);
        if P=Q then Break; I:=Max(0,Dim(Copy(Pattern,Q,P-Q)));
        SetLength(Segments,Length(Segments)+1); Segments[High(Segments)]:=I; Inc(Period,I);
      end;
      Count:=Length(Segments);
      if Odd(Count) then begin
        SetLength(Segments,Count*2); for I:=0 to Count-1 do Segments[Count+I]:=Segments[I]; Period:=Period*2;
      end;
      if Period<=0 then Exit;
      Count:=Min(2048,Result.W div Period); Align:=Argument(1); Pad:=Result.W-Count*Period;
      Start:=Pad div 2; if Align='x' then Start:=Pad div (Count+1);
      for I:=0 to Count-1 do begin
        Q:=Start+I*Period; if Align='x' then Q:=I*Period+(I+1)*Pad div (Count+1);
        for J:=0 to High(Segments) do begin
          if not Odd(J) and (Segments[J]>0) then begin
            Rule:=TDraftBox.Create; Rule.Shape:=22; Rule.Color:=FDefaultColor; Rule.X:=Q;
            Rule.W:=Segments[J]; Rule.H:=H; Rule.Y:=Result.Baseline-H-Lift; Result.Children.Add(Rule);
          end;
          Inc(Q,Segments[J]);
        end;
      end;
      Exit;
    end;
    Rule:=TDraftBox.Create; Rule.Shape:=22; Rule.Color:=FDefaultColor;
    Rule.W:=Result.W; Rule.H:=H; Rule.Y:=Result.Baseline-H-Lift; Result.Children.Add(Rule); Exit;
  end;
  Index:=Node.Children.Count-1; if Index<0 then Exit;
  Field:=TMathNode(Node.Children[Index]); Content:=PreviewArgument(Field,False,Macros);
  if Content.Kind in [mkGroup,mkOptional] then begin Content.Kind:=mkRow; Content.Prefix:=''; Content.Suffix:=''; end;
  TextNodes(Content);
  Draft:=TParagraphDraft.Create;
  Inc(NativeBoxDepth);
  try
    InheritDraft(Draft);
    Draft.FVerticalBox:=(Name='vbox') or (Name='vtop');
    Draft.SuppressParagraphIndent:=not Draft.FVerticalBox;
    Draft.HboxLayout:=(Name<>'parbox') and not Draft.FVerticalBox;
    { The copied argument starts after its braces. Keep disclosure targets in
      document coordinates, including when a box contains another box. }
    Draft.FControlSourceBase:=FControlSourceBase+MathSourceOffset(Field);
    Target:=FMathWidth;
    if Name='parbox' then Target:=Max(1,Dim(Argument(3)));
    Draft.Layout(FCanvas,Content,Target+20,True,FMathBaseSize,nil,FSource,FScale,MeasureEm(FMathBaseSize));
    Body:=Draft.DetachContent(-1); NaturalW:=Body.W;
    if Name='parbox' then NaturalW:=Target;
    if (Name='minsizebox') or (Name='maxsizebox') then begin
      Factor:=1;
      for I:=0 to 1 do if Argument(I)<>'!' then begin
        if I=0 then W:=Max(1,Body.W) else W:=Max(1,Body.Baseline);
        Target:=Max(0,Dim(Argument(I),W));
        if Name='minsizebox' then Factor:=Max(Factor,Target/W) else Factor:=Min(Factor,Target/W);
      end;
      Body.Scale(EnsureRange(Factor,0.01,100.0)); NaturalW:=Body.W;
    end;
    if Name='adjustbox' then begin
      Entries:=DiagramOptions(Argument(0));
      for Entry in Entries do begin
        Factor:=1;
        if (Entry.Name='width') or (Entry.Name='max width') or (Entry.Name='min width') then begin
          Target:=Max(1,Dim(Entry.Value,Body.W));
          if (Entry.Name='width') or ((Entry.Name='max width') and (Body.W>Target)) or
            ((Entry.Name='min width') and (Body.W<Target)) then Factor:=Target/Max(1,Body.W);
        end else if (Entry.Name='height') or (Entry.Name='totalheight') or (Entry.Name='max height') or (Entry.Name='min height') then begin
          Target:=Max(1,Dim(Entry.Value,Body.H));
          if (Entry.Name='height') or (Entry.Name='totalheight') or ((Entry.Name='max height') and (Body.H>Target)) or
            ((Entry.Name='min height') and (Body.H<Target)) then Factor:=Target/Max(1,Body.H);
        end else if Entry.Name='scale' then Factor:=StrToFloatDef(Entry.Value,1,DefaultFormatSettings);
        Body.Scale(EnsureRange(Factor,0.01,100.0));
      end;
      NaturalW:=Body.W;
    end;
    Body.W:=NaturalW; H:=Body.Baseline; Depth:=Max(0,Body.H-H); W:=NaturalW;
    if (Name='makebox') or (Name='framebox') then begin
      Value:=Argument(0); if Value<>'' then W:=Max(0,Dim(Value,NaturalW)); Align:=Argument(1);
      if Align='r' then Body.X:=W-NaturalW else if (Align<>'l') and (Align<>'s') then Body.X:=(W-NaturalW) div 2;
      if Align='s' then DistributeBoxGlue(Body,W-Body.NaturalWidth,False);
    end;
    Result.Children.Add(Body); Result.W:=W; Result.H:=Body.H; Result.Baseline:=Body.Baseline;
    if IsPrimitiveBox(Name) then begin
      if Draft.FVerticalBox then begin
        H:=Body.H-Body.InkBelow;
        if Name='vbox' then Result.Baseline:=H;
      end;
      P:=1; ReadTeXCommand(Node.Text,P);
      if ReadTeXBoxDimension(Node.Text,P,Key,Value) then begin
        Target:=Dim(Value);
        if Draft.FVerticalBox then begin
          if Key='to' then Dec(Target,H);
          DistributeBoxGlue(Body,Target,True);
          Inc(Result.H,Target);
          if Name='vbox' then Inc(Result.Baseline,Target);
        end else begin
          if Key='to' then Result.W:=Target else Inc(Result.W,Target);
          DistributeBoxGlue(Body,Result.W-Body.NaturalWidth,False);
        end;
      end;
      Result.HasInkMetric:=True; Result.InkAbove:=Result.Baseline; Result.InkBelow:=Result.H-Result.Baseline;
    end;
    if Name='parbox' then PositionParagraphBox(Result,Body,Size,Argument(0),Argument(2),Argument(1));
    DrawFrame:=(Name='framebox') or (Name='fbox') or (Name='fcolorbox');
    if Name='adjustbox' then for Entry in Entries do if Entry.Name='frame' then DrawFrame:=True;
    if DrawFrame or (Name='colorbox') then begin
      Pad:=Max(0,Round(Points*FStyles.BoxPoints(lmFrameSep,Macros)));
      RulePoints:=FStyles.BoxPoints(lmFrameRule,Macros);
      Stroke:=0; if DrawFrame and (RulePoints>0) then Stroke:=Max(1,Round(RulePoints*Points));
      if Name='colorbox' then Result.FillColor:=DocumentColor(Argument(1),Argument(0),HeadingContext);
      if Name='fcolorbox' then begin Result.Color:=DocumentColor(Argument(1),Argument(0),HeadingContext); Result.FillColor:=DocumentColor(Argument(2),Argument(0),HeadingContext); end;
      Inc(Body.X,Pad+Stroke); Body.Y:=Pad+Stroke;
      Inc(Result.W,2*(Pad+Stroke)); Inc(Result.H,2*(Pad+Stroke)); Inc(Result.Baseline,Pad+Stroke);
      Result.SetFrame(Stroke);
    end;
    if Name='adjustbox' then for Entry in Entries do begin
      if (Entry.Name='margin') or (Entry.Name='padding') then begin
        Pad:=Dim(Entry.Value); Inc(Body.X,Pad); Inc(Body.Y,Pad);
        Inc(Result.W,2*Pad); Inc(Result.H,2*Pad); Inc(Result.Baseline,Pad);
      end else if (Entry.Name='center') or (Entry.Name='left') or (Entry.Name='right') then begin
        Target:=FMathWidth; if Entry.HasValue then Target:=Dim(Entry.Value,Target);
        W:=Max(0,Target-Result.W); if Entry.Name='center' then W:=W div 2 else if Entry.Name='left' then W:=0;
        { Keep the frame and its content together inside the alignment box. }
        Rule:=Result; Result:=TDraftBox.Create; Result.W:=Target; Result.H:=Rule.H; Result.Baseline:=Rule.Baseline;
        Rule.X:=W; Result.Children.Add(Rule); Result.ID:=Node.ID; Rule.ID:=-1;
      end;
    end;
    if Name='raisebox' then begin
      Lift:=Dim(Argument(0)); H:=Max(0,Body.Baseline+Lift); Depth:=Max(0,Body.H-Body.Baseline-Lift);
      Value:=Argument(1); if Value<>'' then H:=Max(0,Dim(Value,H));
      Value:=Argument(2); if Value<>'' then Depth:=Max(0,Dim(Value,Depth));
      Result.Baseline:=H; Result.H:=H+Depth; Body.Y:=H-Body.Baseline-Lift;
    end;
  finally Dec(NativeBoxDepth); Draft.Free; Content.Free; end;
end;
