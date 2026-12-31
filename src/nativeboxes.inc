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

procedure TParagraphDraft.TransformBox(var Body:TDraftBox; Size:Integer; const Name,Option,Second:string; Centered:Boolean);
var XSpec,YSpec,K,V,Origin:string; SX,Units,ImageScale,RulePoints:Double; Posn,Turns,Target,W:Integer;
    Total,Keep:Boolean; Rule:TDraftBox;
  function Dim(const Text:string; Default:Integer=0):Integer;
  begin Result:=BoxDimension(Text,Body,Size,FMathWidth,Default); end;
  procedure Transform(X,Y:Double; Angle:Double=0; OX:Double=0; OY:Double=0);
  var Layer:TGraphicBox;
  begin
    if (Turns>=24) or (Abs(X)*Max(Body.W,1)>65535) or (Abs(Y)*Max(Body.H,1)>65535) then Exit;
    if (Name='includegraphics') and (Body.Shape=10) and (Angle=0) and (X>=0) and (Y>=0) then begin
      Body.MeasureWidth(Body.NaturalWidth*X); Body.H:=Round(Body.H*Y); Body.Baseline:=Body.H; Exit;
    end;
    if (Angle=0) and (X=Y) and (X>0) and (X<=64) then begin
      if X<>1 then begin Body.Scale(X); Inc(Turns); end;
      Exit;
    end;
    if Angle=0 then OY:=Body.Baseline;
    Inc(Turns);
    Layer:=TGraphicBox.Create; Layer.Children.Add(Body); Layer.Size:=Size;
    Layer.Shape:=GraphicBoxShape; Layer.W:=Body.W; Layer.H:=Body.H; Layer.Baseline:=Body.Baseline;
    Layer.Transform.Layout(X,Y,Angle,OX,OY,Layer.W,Layer.H,Layer.Baseline);
    if (Name<>'includegraphics') and (NativeBoxDepth=1) and (Turns=1) then Body.Scale(Layer.Transform.RasterScale(Body.W,Body.H));
    Layer.HasInkMetric:=True; Layer.InkAbove:=Layer.Baseline; Layer.InkBelow:=Layer.H-Layer.Baseline;
    Body:=Layer;
  end;
  procedure Resize(const X,Y,Limit:string; Full:Boolean);
  var A,B:Double; Above:Integer;
  begin
    Above:=Body.Baseline; if Full then Above:=Body.H;
    A:=1; B:=1;
    if (X<>'!') and (Body.NaturalWidth>0) then A:=Dim(X,Body.W)/Body.NaturalWidth;
    if (Y<>'!') and (Above>0) then B:=Dim(Y,Above)/Above;
    if X='!' then A:=B else if Y='!' then B:=A;
    if Limit='min' then A:=Max(1.0,Max(A,B))
    else if Limit='max' then A:=Min(1.0,Min(A,B))
    else if Keep then A:=Min(A,B) else begin Transform(A,B); Exit; end;
    Transform(A,A);
  end;
  procedure Rotate(const Angle,Args:string; Centered:Boolean);
  var X,Y:Double; Ch:Char; N:Integer; Key,Value:string;
  begin
    X:=0; Y:=Body.Baseline; Units:=360;
    if Centered then begin X:=Body.W/2; Y:=Body.H/2; end;
    N:=1;
    while N<=Length(Args) do begin
      SplitTeXOption(NextTeXListItem(Args,N),Key,Value);
      case Key of
        'origin':for Ch in Value do case Ch of
          'l':X:=0; 'r':X:=Body.W;
          't':Y:=0; 'b':Y:=Body.H; 'B':Y:=Body.Baseline;
        end;
        'x':X:=Dim(Value); 'y':Y:=Body.Baseline-Dim(Value);
        'units':Units:=TeXDecimal(Value,360);
      end;
    end;
    if Abs(Units)>1E-6 then Transform(1,1,Frac(TeXDecimal(Angle,0)/Units)*360,X,Y);
  end;
  procedure Flush;
  begin
    if (XSpec<>'!') or (YSpec<>'!') then Resize(XSpec,YSpec,'',Total)
    else if ImageScale<>1 then Transform(ImageScale,ImageScale);
    ImageScale:=1;
    XSpec:='!'; YSpec:='!';
  end;
  procedure Pair;
  var N:Integer;
  begin
    XSpec:=V; YSpec:=V;
    if Copy(V,1,1)<>'{' then Exit;
    N:=1; XSpec:=ReadTeXArgument(V,N); YSpec:=ReadTeXArgument(V,N);
  end;
  procedure PadBox;
  var Layer:TDraftBox; Border,Inset:Integer;
  begin
    Border:=0; Inset:=0;
    if (K='frame') or (K='fbox') then begin
      RulePoints:=FStyles.BoxPoints(lmFrameRule,Macros);
      if RulePoints>0 then Border:=Max(1,Round(RulePoints*FPointPixels));
      Border:=Max(0,Dim(V,Border));
      if K='fbox' then Inset:=Max(0,Round(FPointPixels*FStyles.BoxPoints(lmFrameSep,Macros)));
    end else Inset:=Dim(V);
    if Turns>=24 then Exit;
    Inc(Turns); Inc(Inset,Border);
    Layer:=TDraftBox.Create; Layer.Children.Add(Body); Layer.Color:=FDefaultColor;
    Body.X:=Inset; Body.Y:=Inset;
    Layer.W:=Body.W+2*Inset; Layer.H:=Body.H+2*Inset; Layer.Baseline:=Body.Baseline+Inset;
    if Border>0 then Layer.SetFrame(Border);
    Body:=Layer;
  end;
begin
  Turns:=0; Keep:=False; Total:=False; ImageScale:=1;
  case Name of
    'scalebox':begin SX:=TeXDecimal(Option,1); Transform(SX,TeXDecimal(Second,SX)); end;
    'reflectbox':Transform(-1,1);
    'rotatebox':Rotate(Second,Option,Centered);
    'adjustbox','includegraphics':begin
      XSpec:='!'; YSpec:='!'; Posn:=1; Origin:=Second;
      while Posn<=Length(Option) do begin
        SplitTeXOption(NextTeXListItem(Option,Posn),K,V);
        case K of
          'origin':begin Origin:=V; if V='' then Origin:='c'; Continue; end;
          'scale':if Name='includegraphics' then begin ImageScale:=TeXDecimal(V,1); Continue; end;
          'keepaspectratio':begin Keep:=V<>'false'; Continue; end;
          'width':begin XSpec:=V; Continue; end;
          'height','totalheight':begin YSpec:=V; Total:=K='totalheight'; Continue; end;
        end;
        if (Name='includegraphics') and (K<>'angle') then Continue;
        Flush;
        case K of
          'min width','max width':Resize(V,'!',Copy(K,1,3),False);
          'min height','max height','min totalheight','max totalheight':
            Resize('!',V,Copy(K,1,3),Pos('total',K)>0);
          'min size','max size','min totalsize','max totalsize','scale':begin
            Pair;
            if K='scale' then begin SX:=TeXDecimal(XSpec,1); Transform(SX,TeXDecimal(YSpec,SX)); end
            else Resize(XSpec,YSpec,Copy(K,1,3),Pos('total',K)>0);
            XSpec:='!'; YSpec:='!';
          end;
          'reflect':Transform(-1,1);
          'angle','rotate':Rotate(V,'origin='+Origin,Origin<>'');
          'frame','fbox','margin','padding':PadBox;
          'valign':case V of
            't':Body.Baseline:=Round(0.7*ClassBaseline(DocumentFontSize)*FPointPixels);
            'T':Body.Baseline:=0;
            'M':Body.Baseline:=Body.H div 2;
            'm':Body.Baseline:=Body.H div 2+Dim('1ex');
            'c':Body.Baseline:=Body.H div 2+Round(0.25*MeasureEm(Size));
            'b':Body.Baseline:=Body.H-Round(0.3*ClassBaseline(DocumentFontSize)*FPointPixels);
            'B':Body.Baseline:=Body.H;
          end;
          'left','center','right':begin
            Target:=Max(0,Dim(V,FMathWidth)); W:=Max(0,Target-Body.W);
            if K='center' then W:=W div 2 else if K='left' then W:=0;
            if Turns>=24 then Continue;
            Inc(Turns); Rule:=TDraftBox.Create; Rule.W:=Target; Rule.H:=Body.H; Rule.Baseline:=Body.Baseline;
            Body.X:=W; Rule.Children.Add(Body); Body:=Rule;
          end;
        end;
      end;
      Flush;
    end;
    else Resize(Option,Second,Copy(Name,1,3),Name[Length(Name)]='*');
  end;
end;
function TParagraphDraft.NativeBox(Node:TMathNode; Size:Integer; Mode:TNativeBoxMode):TDraftBox;
var Info:TMacroInfo; Name,Align,Value,Pattern,Key:string; Content,Field:TMathNode; State:TMacroRegistry;
    Draft:TParagraphDraft; Body,Rule,Child:TDraftBox;
    I,J,Q,Count,Period,Start,Index,W,H,Depth,Lift,Pad,Stroke,NaturalW,Target,P:Integer; Points,RulePoints:Double;
    Segments:array of Integer; Factor:Double; DrawFrame,OldMarks:Boolean;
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
      State.ApplyDefinitions(Copy(FSource,1,Max(0,Node.SourceStart)));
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
    if Draft.HboxLayout then Draft.HideEnvironmentCaptions:=True;
    { The copied argument starts after its braces. Keep disclosure targets in
      document coordinates, including when a box contains another box. }
    Draft.FControlSourceBase:=FControlSourceBase+MathSourceOffset(Field);
    Target:=FMathWidth;
    if Name='parbox' then Target:=Max(1,Dim(Argument(3)));
    Draft.Layout(FCanvas,Content,Target+20,True,FMathBaseSize,nil,FSource,FScale,MeasureEm(FMathBaseSize));
    Body:=Draft.DetachContent(-1); NaturalW:=Body.W;
    if Name='parbox' then NaturalW:=Target;
    if IsGraphicBox(Name) or (Name='adjustbox') then begin
      Key:=''; Value:='';
      if Name<>'reflectbox' then Key:=Trim(Argument(0));
      if Name<>'adjustbox' then Value:=Trim(Argument(1));
      TransformBox(Body,Size,Name,Key,Value,TMathNode(Node.Children[0]).Prefix<>'');
      Result.Children.Add(Body); Result.MeasureWidth(Body.NaturalWidth);
      Result.H:=Body.H; Result.Baseline:=Body.Baseline;
      Result.HasInkMetric:=True; Result.InkAbove:=Result.Baseline; Result.InkBelow:=Result.H-Result.Baseline;
      Exit;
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
    if Name='raisebox' then begin
      Lift:=Dim(Argument(0)); H:=Max(0,Body.Baseline+Lift); Depth:=Max(0,Body.H-Body.Baseline-Lift);
      Value:=Argument(1); if Value<>'' then H:=Max(0,Dim(Value,H));
      Value:=Argument(2); if Value<>'' then Depth:=Max(0,Dim(Value,Depth));
      Result.Baseline:=H; Result.H:=H+Depth; Body.Y:=H-Body.Baseline-Lift;
    end;
  finally Dec(NativeBoxDepth); Draft.Free; Content.Free; end;
end;
