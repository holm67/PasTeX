{ SPDX-License-Identifier: GPL-3.0-or-later }
function TParagraphDraft.MultipleColumns(Node:TMathNode; Size,Width:Integer; out Skip,Depth:Integer):TDraftBox;
var D:TParagraphDraft; Paper:TDocumentMeasurements; Cols,Gap,Rule,H,First,After,TopSkip:Integer;
    I,J,K,P,Col,Line,MaxDepth,Room,LastRow:Integer; OptionalSize:string; Body:TMathNode; Row:TPageRow; Part:TDraftBox;
    Targets:array of TColumnBox; Target:TColumnBox; Ends,Shifts:TPageShifts; Step:Double; Lines:TPageLines;
begin
  Skip:=0; Depth:=0;
  if (NativeBoxDepth>=16) or (Node.Children.Count=0) then Exit(DefinitionBox(Node,Size,Width));
  Body:=TMathNode(Node.Children.Last);
  P:=1; ReadTeXCommand(Node.Prefix,P); ReadTeXGroup(Node.Prefix,P,'{','}');
  Cols:=EnsureRange(StrToIntDef(Trim(ReadTeXGroup(Node.Prefix,P,'{','}')),2),2,20);
  Paper:=DocumentMeasurements(HeadingContext,TeXEngine);
  Skip:=Round(Paper.MultiColumnSep*FPointPixels);
  Gap:=EnsureRange(Round(Paper.Lengths.Values[lmColumnSep]/ScaledPointsPerPoint*FPointPixels),0,Width div Cols);
  Step:=(Width+Gap)/Cols; Rule:=0;
  if Paper.ColumnRule>0 then Rule:=Min(Gap,Max(1,Round(Paper.ColumnRule*FPointPixels)));
  H:=Max(1,Round(Paper.Height*FPointPixels)); TopSkip:=Round(FTextStyle.Points*FPointPixels);
  MaxDepth:=Max(1,TopSkip div 2);
  D:=TParagraphDraft.Create; Inc(NativeBoxDepth);
  try
    InheritDraft(D); D.SuppressParagraphIndent:=False; D.PageLayout:=True;
    D.FLineWidth:=Max(1,Round(Step)-Gap);
    D.Layout(FCanvas,Body,D.FLineWidth+20,True,FMathBaseSize,nil,FSource,FScale,MeasureEm(FMathBaseSize));
    Lines:=D.PageLines;
    Result:=TDraftBox.Create; Result.W:=Width; Result.ID:=Node.ID; First:=0;
    if Length(Lines)=0 then begin
      Part:=D.DetachRootBox; Result.Children.Add(Part); Part.X:=-10;
      Result.H:=TopSkip; Result.Baseline:=TopSkip; Exit;
    end;
    Room:=H;
    if PageLayout and not FInheritedContext then begin
      if ColumnRoom>0 then Room:=ColumnRoom;
      FColumnMeasure.Room:=Room; FColumnMeasure.Target:=Room;
      FColumnMeasure.Minimum:=Round(Paper.PreMultiColumns*FPointPixels);
      if Node.Children.Count>2 then begin
        OptionalSize:=TMathNode(Node.Children[1]).TeX; P:=1;
        OptionalSize:=ReadTeXGroup(OptionalSize,P,'[',']');
        FColumnMeasure.Minimum:=Round(TeXLength(OptionalSize,Paper.Lengths,Paper.PreMultiColumns)*FPointPixels);
      end;
    end;
    SetLength(Targets,Length(Lines));
    while First<Length(Lines) do begin
      After:=SplitColumns(Lines,First,Cols,Room,TopSkip,MaxDepth,Node.Text='multicols',Shifts,Ends);
      Room:=H;
      Row:=TPageRow.Create; Result.Children.Add(Row); Row.ID:=Node.ID; Row.W:=Width;
      if (After<Length(Lines)) or ((Node.Text='multicols*') and not FInheritedContext) then
        Row.PagePenalty:=PageEjectPenalty;
      Row.RowStart:=Lines[First].SourceOffset; Row.StartsPageLine:=True; Row.HasInkMetric:=True;
      Row.Baseline:=Max(TopSkip,Integer(Lines[First].Ascent)); Row.InkAbove:=Row.Baseline;
      if First=0 then Result.Baseline:=Row.Baseline;
      K:=First;
      for Col:=0 to High(Ends) do begin
        if K=Ends[Col] then Break;
        Target:=TColumnBox.Create; Row.Children.Add(Target); Target.Number:=Col+1;
        Target.X:=Round(Col*Step); Target.W:=D.FLineWidth;
        for J:=K to Ends[Col]-1 do Targets[J]:=Target;
        K:=Ends[Col];
      end;
      LastRow:=First; First:=After;
    end;
    { Move the original boxes, retaining the fields, glyph runs and hit
      positions used for typing, selection and source disclosure. }
    for I:=0 to D.FRoot.Children.Count-1 do begin
      Line:=EnsureRange(D.FPageGroups[I],0,High(Targets)); Target:=Targets[Line];
      Part:=TDraftBox(D.FRoot.Children.Transfer(I,Target.Children));
      Dec(Part.X,10); Inc(Part.Y,Shifts[Line]);
      if not (Part.VerticalBoundary or Part.VerticalAdjustment) then
        Target.H:=Max(Target.H,Part.Y+InkBottom(Part));
    end;
    for I:=0 to Result.Children.Count-1 do begin
      Row:=TPageRow(Result.Children[I]); Row.Y:=Result.H; Row.H:=Row.Baseline;
      for J:=0 to Row.Children.Count-1 do Row.H:=Max(Row.H,TDraftBox(Row.Children[J]).H);
      if I=0 then begin
        if Result.Children.Count>1 then FColumnMeasure.Extent:=MaxInt
        else FColumnMeasure.Extent:=Row.H;
      end;
      Row.InkBelow:=Row.H-Row.Baseline; Inc(Result.H,Row.H);
      if Rule>0 then for J:=1 to Cols-1 do begin
        Part:=TDraftBox.Create; Part.Shape:=22; Part.Color:=FDefaultColor;
        Part.X:=Round(J*Step)-(Gap+Rule) div 2; Part.W:=Rule; Part.H:=Row.H;
        Row.Children.Add(Part);
      end;
    end;
    for I:=LastRow to High(Lines) do
      Depth:=Max(Depth,Lines[I].Top+Lines[I].InkOffset+Lines[I].Ascent+Shifts[I]);
    Depth:=Max(0,Row.H-Depth);
  finally Dec(NativeBoxDepth); D.Free; end;
end;
function TParagraphDraft.EnvironmentBox(Node:TMathNode; Size,Width:Integer):TDraftBox;
var D:TParagraphDraft; Body,Title,Option,Field:TMathNode; B,Header:TDraftBox;
    P,I,Target,Rule,Separation,LeftPad,RightPad,TopPad,BottomPad,Top,Arc,OuterArc:Integer;
    Value,Settings,Name,Raw,Position,Inner,HeightSpec:string; Options:TStringList; Points:Double;
  procedure ReadOptions(const Text:string; Depth:Integer=0);
  var Entry:TDiagramOption; V:string;
  begin
    if Depth>8 then Exit;
    for Entry in DiagramOptions(Text) do begin
      V:=Trim(Entry.Value);
      if (Length(V)>=2) and (V[1]='{') and (V[Length(V)]='}') then V:=Copy(V,2,Length(V)-2);
      if (V='') and (Options.Values[Entry.Name+'/.style']<>'') then ReadOptions(Options.Values[Entry.Name+'/.style'],Depth+1)
      else begin
        if (V='') and (Pos('=',Entry.Original)=0) then V:='true';
        Options.Values[Entry.Name]:=V;
      end;
    end;
  end;
  function Dimension(const Key,Default:string):Integer;
  begin
    Value:=Options.Values[Key]; if Value='' then Value:=Default;
    Result:=DraftDimension(Value,MeasureEm(Size),Target,0,Points);
  end;
  function ColorOption(const Key,Default:string):TColor;
  var V:string;
  begin V:=Options.Values[Key]; if V='' then V:=Default; Result:=DocumentColor(V,'',HeadingContext); end;
  function Content(N:TMathNode; W:Integer; Color:TColor; const Style:string):TDraftBox;
  begin
    D:=TParagraphDraft.Create;
    try
      InheritDraft(D);
      ApplyTextStyle(D.TextStyleSeed,Style,Directory); D.TextColorSeed:=Color;
      { Keep the document's point-to-pixel scale; TextStyleSeed already carries
        the inherited font size. Scaling both would enlarge the contents twice. }
      D.Layout(FCanvas,N,Max(40,W)+20,True,FMathBaseSize,nil,FSource,FScale,MeasureEm(FMathBaseSize));
      Result:=D.DetachContent(Max(1,W));
    finally D.Free; end;
  end;
begin
  if NativeBoxDepth>=16 then Exit(DefinitionBox(Node,Size,Width));
  Inc(NativeBoxDepth);
  try
  Result:=TDraftBox.Create; Result.ID:=Node.ID; Body:=nil; Title:=nil;
  for I:=0 to Node.Children.Count-1 do begin
    Field:=TMathNode(Node.Children[I]);
    if Field.Kind<>mkOptional then Body:=Field
    else for P:=0 to Field.Children.Count-1 do begin
      Option:=TMathNode(Field.Children[P]); if Option.Text='@boxtitle' then Title:=Option;
    end;
  end;
  if Body=nil then Exit;
  if Node.Text='minipage' then begin
    P:=1; ReadTeXCommand(Node.Prefix,P); ReadTeXGroup(Node.Prefix,P,'{','}');
    Position:=ReadTeXGroup(Node.Prefix,P,'[',']');
    HeightSpec:=ReadTeXGroup(Node.Prefix,P,'[',']');
    Inner:=ReadTeXGroup(Node.Prefix,P,'[',']'); if Inner='' then Inner:=Position;
    Value:=ReadTeXGroup(Node.Prefix,P,'{','}'); Points:=FPointPixels;
    Target:=Max(1,DraftDimension(Value,MeasureEm(Size),Width,Width,Points));
    B:=Content(Body,Target,FDefaultColor,''); Result.Children.Add(B); Result.W:=Target;
    if (B.H=0) and not HideEditingMarks and (B.Children.Count>0) then begin
      Header:=TDraftBox(B.Children[0]); Header.Shape:=12; Header.Color:=clGray;
      Header.W:=Max(16,Header.W); B.H:=Header.H; B.Baseline:=Header.Baseline;
    end;
    PositionParagraphBox(Result,B,Size,Position,Inner,HeightSpec);
    if not HideEditingMarks and not HideEnvironmentCaptions then begin
      Header:=EditingCaption('minipage'); Header.Y:=Result.H+3;
      Result.Children.Add(Header); Inc(Result.H,Header.H+4);
    end;
    Exit;
  end;
  if (Node.Text='wrapfigure') or (Node.Text='wraptable') then begin
    Result.Free; Result:=Content(Body,Width,FDefaultColor,''); Result.ID:=Node.ID; Exit;
  end;
  Options:=TStringList.Create;
  try
    Settings:=HeadingContext; P:=1;
    while NextTeXCommand(Settings,P,Name) do begin
      if Name='tcbset' then ReadOptions(ReadTeXGroup(Settings,P,'{','}'));
    end;
    P:=1; ReadTeXCommand(Node.Prefix,P); ReadTeXGroup(Node.Prefix,P,'{','}');
    Value:=ReadTeXGroup(Node.Prefix,P,'[',']');
    for I:=0 to Node.Children.Count-1 do begin
      Option:=TMathNode(Node.Children[I]);
      if Option.Kind=mkOptional then begin Raw:=Option.TeX; P:=1; Value:=ReadTeXGroup(Raw,P,'[',']'); Break; end;
    end;
    ReadOptions(Value); Target:=Width; Points:=MeasureEm(Size)/MathFontPoints(0);
    if Options.Values['width']<>'' then Target:=EnsureRange(Dimension('width','0pt'),40,Max(40,Width));
    Rule:=Max(0,Dimension('boxrule','0.5mm')); Separation:=Dimension('boxsep','1mm');
    LeftPad:=Rule+Separation+Dimension('left','4mm'); RightPad:=Rule+Separation+Dimension('right','4mm');
    TopPad:=Rule+Separation+Dimension('top','2mm'); BottomPad:=Rule+Separation+Dimension('bottom','2mm');
    Arc:=Max(0,Dimension('arc','1mm')); OuterArc:=Arc+Rule;
    if Options.Values['outer arc']<>'' then OuterArc:=Max(0,Dimension('outer arc','0pt'));
    if (Options.Values['sharp corners']='true') or (Options.Values['sharpish corners']='true') then begin Arc:=0; OuterArc:=0; end;
    Result.Shape:=21; Result.Color:=ColorOption('colframe','black!75'); Result.FillColor:=ColorOption('colback','black!5');
    Result.Art.AccentHeight:=Rule; Result.Art.AccentWidth:=2*OuterArc; Result.Art.BoxInnerArc:=2*Arc; Top:=0;
    if (Title<>nil) and (Title.Children.Count>0) then begin
      I:=Rule+Separation+Dimension('lefttitle',Options.Values['left']);
      if Options.Values['lefttitle']='' then I:=LeftPad;
      Header:=Content(Title,Max(40,Target-I-RightPad),ColorOption('coltitle','white'),Options.Values['fonttitle']);
      Header.X:=I; Header.Y:=Rule+Separation+Dimension('toptitle','0pt');
      Top:=Header.Y+Header.H+Separation+Dimension('bottomtitle','0pt');
      Result.Art.BoxTitleHeight:=Top+Rule; Result.Art.BoxTitleColor:=Result.Color;
      if Options.Values['colbacktitle']<>'' then Result.Art.BoxTitleColor:=ColorOption('colbacktitle','black!50')
      else if Options.Values['title filled']='true' then Result.Art.BoxTitleColor:=NamedColor('black!50');
      Result.Children.Add(Header);
    end;
    Name:=Options.Values['coltext']; if Name='' then Name:=Options.Values['colupper']; if Name='' then Name:='black';
    B:=Content(Body,Max(40,Target-LeftPad-RightPad),DocumentColor(Name,'',HeadingContext),Options.Values['fontupper']);
    B.X:=LeftPad; B.Y:=Top+TopPad;
    Result.W:=Target; Result.H:=Max(2*(Arc+Rule),B.Y+B.H+BottomPad);
    Result.Baseline:=B.Y+B.Baseline; Result.Children.Add(B);
  finally Options.Free; end;
  finally Dec(NativeBoxDepth); end;
end;
