{ SPDX-License-Identifier: GPL-3.0-or-later }
{ Only inspect fields in this row. Tags and labels retain their editing IDs. }
function TParagraphDraft.EquationTag(Body:TMathNode; Size,Offset,First,After,Row:Integer;
  Numbered:Boolean):TDraftBox;
var I,LabelStart,OldHeight:Integer; Field,Tag:TMathNode; Mark:TContextMark;
    Piece:TDraftBox; Number,OldFont:string; OldStyle:TFontStyles; WasMath:Boolean;
  procedure AddPart(const Text:string; ID:Integer=-1);
  begin
    Piece:=Leaf(Text,ID,Size,0);
    if ID<0 then Piece.CharCount:=0 else Piece.CharCount:=UTF8Length(Text);
    Piece.X:=Result.W; Inc(Result.W,Piece.W);
    Result.H:=Max(Result.H,Piece.H); Result.Baseline:=Max(Result.Baseline,Piece.Baseline);
    Result.Children.Add(Piece);
  end;
  procedure AddArgument(Command:TMathNode; const Left,Right:string);
  var Arg:TMathNode;
  begin
    if Command.Children.Count=0 then Exit;
    Arg:=TMathNode(Command.Children[0]); if Arg.Children.Count=0 then Exit;
    Arg:=TMathNode(Arg.Children[0]);
    if Left<>'' then AddPart(Left);
    AddPart(Arg.Text,Arg.ID);
    if Right<>'' then AddPart(Right);
  end;
begin
  Result:=nil; Tag:=nil; LabelStart:=After;
  for I:=First to After-1 do begin
    Field:=TMathNode(Body.Children[I]);
    if not Field.EquationMark then Continue;
    case Field.Text of
      '\tag','\tag*':Tag:=Field;
      '\notag','\nonumber':Numbered:=False;
      '\label':if not HideEditingMarks and (LabelStart=After) then LabelStart:=I;
    end;
  end;
  Number:='';
  if Tag=nil then begin
    Mark:=nil; if Context<>nil then Mark:=Context.Mark(Offset,Row);
    if Numbered then Inc(FEquationCounter);
    if Mark<>nil then begin
      if Mark.BareTag then Number:=Mark.Number
      else if Mark.Number<>'' then Number:='('+Mark.Number+')';
    end else if Numbered then Number:='('+IntToStr(FEquationCounter)+')';
    if (Number='') and (LabelStart=After) then Exit;
  end;
  OldFont:=FDefaultFont; OldStyle:=FDefaultStyle; OldHeight:=FDefaultHeight; WasMath:=FMathLeaf;
  FDefaultFont:='Latin Modern Roman'; FDefaultStyle:=[]; FDefaultHeight:=0; FMathLeaf:=False;
  try
    if (Tag=nil) and (LabelStart=After) then begin
      Result:=Leaf(Number,-1,Size,0); Result.CharCount:=0; Exit;
    end;
    Result:=TDraftBox.Create;
    try
      if Tag=nil then begin if Number<>'' then AddPart(Number); end
      else if Tag.Text='\tag' then AddArgument(Tag,'(',')') else AddArgument(Tag,'','');
      for I:=LabelStart to After-1 do begin
        Field:=TMathNode(Body.Children[I]);
        if Field.Text='\label' then AddArgument(Field,' [',']');
      end;
      for I:=0 to Result.Children.Count-1 do begin
        Piece:=TDraftBox(Result.Children[I]); Piece.Y:=Result.Baseline-Piece.Baseline;
      end;
    except Result.Free; raise; end;
  finally
    FDefaultFont:=OldFont; FDefaultStyle:=OldStyle; FDefaultHeight:=OldHeight; FMathLeaf:=WasMath;
  end;
end;
function TParagraphDraft.FormulaBox(Node:TMathNode; Size,RowPenalty:Integer; DisplayOffset:PInteger):TDraftBox;
var I,Index,Start,Stop,MaxSize,Base,Distance,Closest,Container,TrimTop,TrimBottom,OldBase,FieldBaseline:Integer; N,Body:TMathNode;
    R:TRect; Have,OldDisplay:Boolean; A:TTeXAnchor; CodeBox:TDraftBox;
    OuterMacros,LocalMacros:TMacroRegistry; OldMath:TTeXMathSize; OuterBody:TMathNode;
  function BoxBaseline(Box:TDraftBox; ID,Y:Integer; out Position:Integer):Boolean;
  var K:Integer;
  begin
    Inc(Y,Box.Y); Result:=(Box.ID=ID) and (Box.W>0);
    if Result then begin Position:=Y+Box.Baseline; Exit; end;
    for K:=0 to Box.Children.Count-1 do
      if BoxBaseline(TDraftBox(Box.Children[K]),ID,Y,Position) then Exit(True);
  end;
begin
  Start:=Node.SourceStart; Stop:=Start+MathSourceLength(Node);
  Body:=Node.SourcePreview; if Body=nil then Body:=TMathNode(Node.Children[0]);
  CodeBox:=nil;
  Have:=False; MaxSize:=0; Base:=0;
  if (FLayout<>nil) and (Length(FLayout.Anchors)>0) then for I:=0 to FNodes.Count-1 do
  begin
    N:=TMathNode(FNodes[I]);
    if (MathSourceOffset(N)<Start+Length(Node.Prefix)) or (MathSourceOffset(N)>Stop-Length(Node.Suffix)) then Continue;
    Index:=AnchorFor(N.ID); if Index<0 then Continue;
    A:=FLayout.Anchors[Index];
    if not Have then begin R:=A.Bounds; Have:=True; end
    else R:=Rect(Min(R.Left,A.Bounds.Left),Min(R.Top,A.Bounds.Top),Max(R.Right,A.Bounds.Right),Max(R.Bottom,A.Bounds.Bottom));
    if A.FontHeight>MaxSize then begin MaxSize:=A.FontHeight; Base:=A.Bounds.Top+A.Baseline; end;
  end;
  Container:=-1;
  if FLayout<>nil then Container:=FLayout.AnchorIndex(Start,FSource,True);
  if Container>=0 then begin R:=FLayout.Anchors[Container].Bounds; Have:=True; end;
  if Have and IsInlineFormula(Node) then
  begin
    Closest:=MaxInt;
    for I:=0 to FNodes.Count-1 do
    begin
      N:=TMathNode(FNodes[I]); if (N.Kind<>mkProse) or (Trim(N.Text)='') then Continue;
      Index:=AnchorFor(N.ID); if Index<0 then Continue;
      A:=FLayout.Anchors[Index];
      if (A.Bounds.Bottom<R.Top-3) or (A.Bounds.Top>R.Bottom+3) then Continue;
      Distance:=Min(Abs(MathSourceOffset(N)-Stop),Abs(MathSourceOffset(N)+Length(N.Text)-Start));
      if Distance<Closest then
      begin Closest:=Distance; Base:=A.Bounds.Top+A.Baseline; end;
    end;
  end;
  OldDisplay:=FDisplayMath; OldBase:=FMathBaseSize; OldMath:=FMathSize;
  if (FTextStyle.Points>0) and (Abs(FTextStyle.Points-FMathSize.Base)>0.0001) then
    SetMathSizes(FMathSize,FTextStyle.Points,Directory,Macros);
  FMathSize.SingleSizeDelimiter:=TeXEngine='lualatex';
  FMathSize.Level:=0; Size:=MathFontSize(0); FMathBaseSize:=Size;
  FDisplayMath:=not IsInlineFormula(Node);
  OuterMacros:=Macros; LocalMacros:=nil;
  if HasMacroDefinitions(Node) and (Macros<>nil) then begin
    LocalMacros:=Macros.Clone; Macros:=LocalMacros; FMacroScopes.Add(Macros);
  end;
  OuterBody:=FDisplayBody;
  if FDisplayMath then FDisplayBody:=Body;
  try
    if FDisplayMath and (Body.Kind=mkRow) then Result:=GridBox(Body,Size,mgNone,'','c',0,Node,RowPenalty)
    else Result:=MathBox(Body,Size);
    if Node.SourcePreview<>nil then CodeBox:=MathBox(TMathNode(Node.Children[0]),Size);
  finally
    FDisplayBody:=OuterBody;
    if LocalMacros<>nil then begin FMacroScopes.Delete(FMacroScopes.Count-1); Macros:=OuterMacros; LocalMacros.Free; end;
  end;
  if (Result.Shape=0) and (not FDisplayMath or (PageLayout and
     not (EquationKind(MathEnvironmentName(Node)) in GridEquations))) then begin
    { TeX measures the math ink. Native font leading belongs to the text
      line and grid displays account for their own row struts. }
    TrimTop:=InkTop(Result); TrimBottom:=InkBottom(Result);
    if TrimBottom>TrimTop then begin
      Result.OffsetChildren(0,-TrimTop);
      Dec(Result.Baseline,TrimTop); Result.H:=TrimBottom-TrimTop;
    end;
  end;
  { Choose the display skip from the typeset equation before the source
    editor adds padding or changes the width of the enclosing box. }
  if FDisplayMath and (DisplayOffset<>nil) then begin
    DisplayOffset^:=Max(0,(FMathWidth-Result.W) div 2);
    if (Result.W=FMathWidth) and (Result.Children.Count>0) and
      ((Macros=nil) or not Macros.LeftTags) then DisplayOffset^:=TDraftBox(Result.Children[0]).X;
  end;
  Result.InlineFlow:=not FDisplayMath;
  FDisplayMath:=OldDisplay; FMathBaseSize:=OldBase; FMathSize:=OldMath; Result.ID:=Node.ID;
  if CodeBox<>nil then begin
    { Equation tags belong to the preview, not to the wider source editor. }
    Result:=SourcePreviewBox(Node,Result,CodeBox,IsInlineFormula(Node));
  end;
  if Have then
  begin
    Result.Anchored:=True;
    if IsInlineFormula(Node) then
      Result.Art.Anchor:=Rect(Round(R.Left*FScale),Round(Base*FScale)-Result.Baseline,0,0)
    else Result.Art.Anchor:=Rect(Round(R.Left*FScale),Round(R.Top*FScale),0,0);
    if not Result.InlineFlow then
      for I:=0 to FNodes.Count-1 do begin
        N:=TMathNode(FNodes[I]);
        if (Trim(N.Text)='') or (MathSourceOffset(N)<Start+Length(Node.Prefix)) or
           (MathSourceOffset(N)>=Stop-Length(Node.Suffix)) then Continue;
        Index:=AnchorFor(N.ID); if Index<0 then Continue;
        if not BoxBaseline(Result,N.ID,0,FieldBaseline) then Continue;
        A:=FLayout.Anchors[Index];
        Result.Art.Anchor.Top:=Round((A.Bounds.Top+A.Baseline)*FScale)-FieldBaseline;
        Break;
      end;
  end;
end;
function TParagraphDraft.ArrayBox(Node:TMathNode; Size:Integer; Kind:TMathGridKind):TDraftBox;
var Body:TMathNode; OldLevel,P:Integer; OldDisplay,OldCramped:Boolean; Anchor:Char;
    L,R,Columns,Option:string; Content:TDraftBox;
begin
  Body:=TMathNode(Node.Children[0]); Columns:=''; Anchor:='c'; L:=''; R:='';
  if Node.Kind=mkCommand then begin
    if (Body.Kind<>mkGroup) or (Body.Children.Count<>1) then Exit(StyledChild(Body,1,False));
    Body:=TMathNode(Body.Children[0]);
  end else begin
    P:=1; ReadTeXCommand(Node.Prefix,P); ReadTeXGroup(Node.Prefix,P,'{','}');
    Option:=ReadTeXGroup(Node.Prefix,P,'[',']');
    if Kind in [mgArray,mgSubarray] then Columns:=ReadTeXGroup(Node.Prefix,P,'{','}');
    if Kind in [mgMatrix,mgSmallMatrix] then begin
      Columns:=Option;
      case Node.Text[1] of
        'p':begin L:='('; R:=')'; end;
        'b':begin L:='['; R:=']'; end;
        'B':begin L:='\{'; R:='\}'; end;
        'v':begin L:='|'; R:='|'; end;
        'V':begin L:='\|'; R:='\|'; end;
      end;
    end else if (Option='b') or (Option='t') then Anchor:=Option[1];
    if Kind=mgCases then begin
      if Pos('rcases',Node.Text)>0 then begin L:='.'; R:='\}'; end
      else begin L:='\{'; R:='.'; end;
    end;
  end;
  OldLevel:=FMathSize.Level; OldDisplay:=FDisplayMath; OldCramped:=FCramped;
  try
    FMathSize.Level:=Ord(Kind in [mgSmallMatrix,mgSubarray]);
    FDisplayMath:=(Kind in [mgAlign,mgGather]) or ((Kind=mgCases) and (Node.Text[1]='d'));
    FCramped:=(Kind=mgSubarray) and ((Node.Text='crampedsubarray') or (Node.Text='\crampedsubstack'));
    Content:=GridBox(Body,MathFontSize(FMathSize.Level),Kind,Columns,Anchor,OldLevel);
  finally FMathSize.Level:=OldLevel; FDisplayMath:=OldDisplay; FCramped:=OldCramped; end;
  if L='' then Exit(Content);
  Result:=DelimitedBox(Content,L,R,Size,Node.ID);
end;
type TMeasuredMathBox=class(TDraftBox)
  { Delimiter and limit selection precedes pixel rounding. }
  Ascent,Descent:Double;
  procedure MeasureVertical(Above,Below:Double);
end;
{ Scripts after a mathchoice attach to a fresh, empty nucleus. }
TMathChoiceBox=class(TMeasuredMathBox);
procedure TMeasuredMathBox.MeasureVertical(Above,Below:Double);
begin
  HasInkMetric:=True; Ascent:=Above; Descent:=Below;
  InkAbove:=Round(Above); InkBelow:=Round(Below);
end;
function TParagraphDraft.GridBox(Node:TMathNode; Size:Integer; Kind:TMathGridKind;
  const Columns:string; Anchor:Char; OuterLevel:Integer; Display:TMathNode; RowPenalty:Integer):TDraftBox;
const TagColumn=-2; TextColumn=-3;
type TGridRow=record
       Above,Below,Extra,Y,Lead,TagOffset:Double;
       Shove:Char; Tag:TDraftBox;
       Penalty,Source:Integer;
     end;
     TGridColumn=record X,Width:Double; Align:Char; end;
var B:TDraftBox; I,Row,Col,First,Top,Bottom:Integer; N:TMathNode;
    Em,Scale,Line,Axis,StrutAbove,StrutBelow,ColumnGap,LineGap,Side,X,Y,Width,TotalHeight,Base:Double;
    Grid:array of TGridColumn; Rows:array of TGridRow; Font:TTeXFontMetric;
    Spread,AlignedAt,Numbered,LeftTags,FlushLeft,Breakable:Boolean;
    LayoutKind:TEquationKind; Env:string; Offset,RowStart,TagWidth,ColCount:Integer;
    Indent,LeftPad,RightPad,PairGap:Double;
  function SingleDisplay:TDraftBox;
  var Tag:TDraftBox; Shift,Available,Reserve:Integer; Separate:Boolean;
  begin
    Result:=MathBox(Node,Size);
    try
      Tag:=EquationTag(Node,Size,Offset,0,Node.Children.Count,0,Numbered);
      if (Tag=nil) and not FlushLeft then Exit;
      Reserve:=0;
      if Tag<>nil then Reserve:=Tag.W+Round(Em/2);
      Available:=Max(FMathWidth,Result.W);
      Separate:=(Reserve>0) and (Available<Result.W+Reserve);
      if Separate then Reserve:=0;
      Shift:=(Available-Result.W) div 2;
      if FlushLeft then Shift:=Min(Round(Indent),Available-Result.W);
      if LeftTags then Shift:=Max(Shift,Reserve)
      else Shift:=Min(Shift,Available-Result.W-Reserve);
      Result.OffsetChildren(Shift,0); Result.MeasureWidth(Available);
      if Tag<>nil then begin
        Result.Children.Add(Tag);
        if not Separate then Tag.Y:=Result.Baseline-Tag.Baseline
        else if LeftTags then Tag.Y:=-Tag.H else Tag.Y:=Result.H;
        if not LeftTags then Tag.X:=Result.W-Tag.W;
        if Tag.Y<0 then begin
          Inc(Result.H,-Tag.Y); Inc(Result.Baseline,-Tag.Y);
          Result.OffsetChildren(0,-Tag.Y);
        end;
        Result.H:=Max(Result.H,Tag.Y+Tag.H);
      end;
    except Result.Free; raise; end;
  end;
  procedure AllocateRow;
  begin
    if Length(Rows)<=Row then SetLength(Rows,Max(4,2*Length(Rows)));
  end;
  procedure FinishCell(Last:Integer);
  var Cell:TDraftBox;
  begin
    Cell:=SequenceBox(Node,First,Last,Size,((Kind=mgAlign) and Odd(Col) and (LayoutKind<>ekEqnarray)) or
      ((LayoutKind=ekMultline) and (Row>0)));
    Cell.Row:=Row; Cell.Col:=Col; Result.Children.Add(Cell);
    if Length(Grid)<=Col then SetLength(Grid,Max(4,2*Length(Grid)));
    ColCount:=Max(ColCount,Col+1); AllocateRow;
    Grid[Col].Width:=Max(Grid[Col].Width,Cell.NaturalWidth);
    with Rows[Row] do begin
      Above:=Max(Above,Max(StrutAbove,MathExtent(Cell,True)));
      Below:=Max(Below,Max(StrutBelow,MathExtent(Cell,False)));
    end;
  end;
  procedure FinishRow(After:Integer);
  var Tag:TDraftBox; J,P,Penalty,Requested:Integer; Field:TMathNode; Mode:TTeXPenaltyMode;
  begin
    FinishCell(After-1);
    if PageLayout and (Display<>nil) and (Display.SourcePreview=nil) then begin
      Rows[Row].Source:=Display.SourceStart;
      if (RowStart>0) and (RowStart<Node.Children.Count) then
        Rows[Row].Source:=TMathNode(Node.Children[RowStart]).SourceStart;
      if After<Node.Children.Count then begin
        Penalty:=RowPenalty;
        for J:=RowStart to After-1 do begin
          Field:=TMathNode(Node.Children[J]);
          if not Field.DisplayBreak then Continue;
          P:=Length('\displaybreak')+1;
          if ReadBreakPenalty(Field.Text,'displaybreak',P,Requested,Mode) then Penalty:=Requested;
        end;
        if Copy(TMathNode(Node.Children[After]).Text,1,3)='\\*' then Penalty:=10000;
        Rows[Row].Penalty:=EnsureRange(Penalty,-10000,10000);
        if Penalty<10000 then Breakable:=True;
      end;
    end;
    if (Display<>nil) and ((LayoutKind<>ekMultline) or (After=Node.Children.Count)) then begin
      if LayoutKind=ekMultline then Tag:=EquationTag(Node,Size,Offset,0,After,0,Numbered)
      else Tag:=EquationTag(Node,Size,Offset,RowStart,After,Row,Numbered);
      if Tag<>nil then begin
        Tag.Col:=TagColumn; Tag.Row:=Row;
        if (LayoutKind=ekMultline) and LeftTags then Tag.Row:=0;
        Result.Children.Add(Tag); Rows[Tag.Row].Tag:=Tag;
      end;
    end;
    Inc(Row); Col:=0; RowStart:=After+1; First:=RowStart;
  end;
  procedure RowSkip(const Code:string);
  var P:Integer; Amount:string; Skip:Double;
  begin
    P:=Pos('[',Code); if P=0 then Exit;
    Amount:=ReadTeXGroup(Code,P,'[',']');
    Skip:=EnsureRange(TeXLength(Amount,DraftLengths(Em,0,Scale),0,[loExpression])*Scale,-10000,10000);
    with Rows[Row-1] do
      if (Skip>0) and not Spread and (Kind in [mgArray,mgCases,mgMatrix]) then Below:=Max(Below,StrutBelow+Skip)
      else Extra:=Skip;
  end;
  function CellEmpty(After:Integer):Boolean;
  var J:Integer; Child:TMathNode;
  begin
    for J:=First to After-1 do begin
      Child:=TMathNode(Node.Children[J]); if (Child.Kind<>mkText) or (Trim(Child.Text)<>'') then Exit(False);
    end;
    Result:=True;
  end;
  procedure AddIntertext;
  var Part,Content:TMathNode; Text:TDraftBox; Draft:TParagraphDraft; AboveSkip,BelowSkip:Double;
  begin
    if (Col>0) or not CellEmpty(I) then FinishRow(I);
    First:=I+1; RowStart:=First;
    if N.Children.Count=0 then Exit;
    Part:=TMathNode(N.Children[0]);
    if Part.TextMode and (Part.Children.Count=1) then begin
      Content:=TMathNode(Part.Children[0]); Draft:=TParagraphDraft.Create;
      try
        InheritDraft(Draft);
        Draft.Layout(FCanvas,Content,Max(40,FMathWidth)+20,True,FMathBaseSize,nil,
          FSource,FScale,MeasureEm(FMathBaseSize));
        Text:=Draft.DetachContent(Max(1,FMathWidth));
      finally Draft.Free; end;
    end else Text:=TextBox(Part,Size);
    Result.Children.Add(Text); Text.Row:=Row; Text.Col:=TextColumn; AllocateRow;
    if N.Text='\shortintertext' then begin AboveSkip:=3; BelowSkip:=3; end
    else TextDisplaySpacing(FTextStyle,False,Directory,AboveSkip,BelowSkip,RegistryLengths(Macros));
    with Rows[Row] do begin
      Text.Y:=Round(Lead+BelowSkip*Scale+Line)-Text.Baseline;
      Lead:=Lead+(AboveSkip+BelowSkip)*Scale+Max(Line,Text.H);
    end;
  end;
  procedure SplitDisplay;
  var GridBox:TDraftBox; K,R,Y:Integer; Part:TPageRow; Cell:TDraftBox;
  begin
    GridBox:=Result; Result:=TDraftBox.Create;
    try
      Result.W:=GridBox.W; Result.H:=GridBox.H; Y:=GridBox.Baseline-Round(Base);
      for R:=0 to High(Rows) do begin
        Part:=TDisplayRow.Create; Result.Children.Add(Part);
        Part.ID:=Display.ID; Part.RowStart:=Rows[R].Source; Part.Size:=Size;
        Part.StartsPageLine:=True; Part.PagePenalty:=Rows[R].Penalty;
        Part.W:=GridBox.W;
        Part.Y:=Y+Round(Rows[R].Y-Rows[R].Above-Rows[R].Lead+Min(0,Rows[R].TagOffset));
        Part.Baseline:=Y+Round(Rows[R].Y)-Part.Y;
        Part.H:=Y+Round(Rows[R].Y+Rows[R].Below+Max(0,Rows[R].TagOffset))-Part.Y;
        Part.HasInkMetric:=True; Part.InkAbove:=Part.Baseline; Part.InkBelow:=Part.H-Part.Baseline;
      end;
      for K:=0 to GridBox.Children.Count-1 do begin
        Cell:=TDraftBox(GridBox.Children[K]);
        Part:=TPageRow(Result.Children[Max(0,Cell.Row)]);
        GridBox.Children.Transfer(K,Part.Children); Dec(Cell.Y,Part.Y);
      end;
      Part:=TPageRow(Result.Children[0]); Result.Baseline:=Part.Y+Part.Baseline;
    finally GridBox.Free; end;
  end;
  procedure DisplayMargins;
  var Natural,Available,TagSpace,Gap,Room:Double; J,Pairs:Integer;
  begin
    Natural:=0;
    for J:=0 to High(Grid) do Natural:=Natural+Grid[J].Width;
    if LayoutKind=ekEqnarray then Natural:=Natural+ColumnGap*High(Grid);
    Pairs:=(Length(Grid)+1) div 2;
    Room:=FMathWidth-Natural-Em/2;
    if LayoutKind in [ekAlign,ekFlush] then Room:=Room-(Pairs-1)*10*Scale;
    if LayoutKind=ekMultline then Room:=FMathWidth-Natural-
      (FStyles.BoxPoints(lmMultlineGap,Macros)+FStyles.BoxPoints(lmMultlineTagGap,Macros))*Scale;
    if FlushLeft then begin
      if LeftTags then Room:=Min(Room,Indent-Em/2) else Room:=Room-Indent;
    end;
    { A tag that collides with the formula gets its own line. Keep other
      rows aligned and leave the width of the text block unchanged. }
    for J:=0 to High(Rows) do with Rows[J] do if Tag<>nil then begin
      if Tag.W<=Room then TagWidth:=Max(TagWidth,Tag.W)
      else if LeftTags then TagOffset:=-Max(Line,Above+StrutBelow)
      else TagOffset:=Max(Line,Below+StrutAbove);
    end;
    TagSpace:=0; if TagWidth>0 then TagSpace:=TagWidth+Em/2;
    LeftPad:=Indent; RightPad:=0;
    if LeftTags then LeftPad:=Max(LeftPad,TagSpace) else RightPad:=TagSpace;
    if LayoutKind=ekMultline then begin
      Gap:=FStyles.BoxPoints(lmMultlineGap,Macros)*Scale;
      TagSpace:=TagWidth+FStyles.BoxPoints(lmMultlineTagGap,Macros)*Scale;
      if LeftTags and (TagWidth>0) then LeftPad:=Max(Indent,TagSpace) else LeftPad:=Max(Indent,Gap);
      if not LeftTags and (TagWidth>0) then RightPad:=TagSpace else RightPad:=Gap;
      Exit;
    end;
    Available:=FMathWidth-Natural; PairGap:=0;
    if (LayoutKind=ekFlush) and (Pairs>1) then
      PairGap:=Max(10*Scale,(Available-LeftPad-RightPad)/(Pairs-1))
    else begin
      if LayoutKind in [ekAlign,ekFlush] then begin
        if FlushLeft then PairGap:=(Available-LeftPad)/Pairs else PairGap:=Available/(Pairs+1);
        PairGap:=Max(10*Scale,PairGap);
        Available:=Available-(Pairs-1)*PairGap;
      end;
      if not FlushLeft then LeftPad:=Max(LeftPad,Min(Available/2,Available-RightPad));
    end;
  end;
  procedure PlaceColumns;
  var J:Integer; Align:Char; Gap:Double;
  begin
    if Display<>nil then DisplayMargins;
    Width:=Side+LeftPad; Gap:=ColumnGap; Align:='c';
    if Kind=mgCases then Align:='l'
    else if Columns<>'' then Align:=Columns[1];
    for J:=0 to High(Grid) do begin
      if LayoutKind=ekEqnarray then Align:='rcl'[1+Min(J,2)]
      else if Kind=mgAlign then begin
        if Odd(J) then Align:='l' else Align:='r';
        if Odd(J) and not AlignedAt then Gap:=PairGap else Gap:=0;
      end;
      Grid[J].Align:=Align; Grid[J].X:=Width;
      Width:=Width+Grid[J].Width;
      if J<High(Grid) then Width:=Width+Gap;
    end;
    Width:=Width+Side;
    if Display<>nil then Width:=Max(FMathWidth,Width+RightPad);
  end;
  procedure PlaceArrayColumns;
  var Spec:TTeXTable; J,K,Count:Integer; ReplacePad,RuleAddsWidth:Boolean;
      Material,Alignment:string; RuleWidth,RuleGap:Double; Rule:TDraftBox;
    procedure InsertMaterial;
    var Tree:TMathNode; Error:string; R:Integer; Part:TDraftBox;
    begin
      if (FExpansionDepth>=16) or (Int64(Length(Rows))*Length(Material)>1048576) then Exit;
      if not ParseMath(Material,Tree,Error,Macros,True,@ParseParagraph) then Exit;
      Inc(FExpansionDepth);
      try
        for R:=0 to High(Rows) do begin
          Part:=MathBox(Tree,Size); Result.Children.Add(Part); ClearBoxIDs(Part);
          Part.Row:=R; Part.Col:=-1; Part.X:=Round(Width);
          Rows[R].Above:=Max(Rows[R].Above,MathExtent(Part,True));
          Rows[R].Below:=Max(Rows[R].Below,MathExtent(Part,False));
          if R=High(Rows) then Width:=Width+Part.NaturalWidth;
        end;
      finally Dec(FExpansionDepth); Tree.Free; end;
    end;
  begin
    Spec:=TTeXTable.Create;
    try
      if not Spec.ReadColumns(Columns) then begin PlaceColumns; Exit; end;
      RuleWidth:=Max(0,FStyles.BoxPoints(lmArrayRuleWidth,Macros)*Scale);
      RuleGap:=FStyles.BoxPoints(lmDoubleRuleSep,Macros)*Scale;
      RuleAddsWidth:=(Macros<>nil) and Macros.HasImport('array.sty');
      Width:=0;
      for J:=0 to Length(Grid) do begin
        Material:=Spec.BoundaryMaterial(J,ReplacePad);
        if (J>0) and not ReplacePad then Width:=Width+Side;
        if Material<>'' then InsertMaterial;
        if J<Length(Spec.Vertical) then begin
          Count:=Min(64,Spec.Vertical[J]);
          for K:=1 to Count do begin
            if K>1 then Width:=Width+RuleGap;
            if RuleWidth=0 then Continue;
            Rule:=TDraftBox.Create; Result.Children.Add(Rule);
            Rule.Shape:=22; Rule.Row:=-1; Rule.Color:=FDefaultColor;
            Rule.W:=Max(1,Round(RuleWidth)); Rule.X:=Round(Width);
            if RuleAddsWidth then Width:=Width+RuleWidth else Dec(Rule.X,Rule.W div 2);
          end;
        end;
        if J=Length(Grid) then Break;
        if not ReplacePad then Width:=Width+Side;
        Alignment:='c';
        if J<Spec.Columns.Count then Alignment:=Spec.ColumnAlignment(J);
        Grid[J].Align:=Alignment[1]; Grid[J].X:=Width; Width:=Width+Grid[J].Width;
      end;
    finally Spec.Free; end;
  end;
begin
  Em:=MathPixels(Size); Scale:=FPointPixels;
  LeftPad:=0; RightPad:=0; Indent:=0; TagWidth:=0; PairGap:=10*Scale;
  LayoutKind:=ekNone; Offset:=0; Numbered:=False; Breakable:=False;
  LeftTags:=(Macros<>nil) and Macros.LeftTags; FlushLeft:=(Macros<>nil) and Macros.FlushMath;
  if Display<>nil then begin
    Env:=MathEnvironmentName(Display); LayoutKind:=EquationKind(Env);
    Offset:=ContextOffset+Display.SourceStart;
    Numbered:=NumberedEquation(LayoutKind,Env);
    if FlushLeft then Indent:=FStyles.BoxPoints(lmMathIndent,Macros)*Scale;
    case LayoutKind of
      ekGather,ekMultline:Kind:=mgGather;
      ekAlign,ekAlignAt,ekFlush,ekEqnarray:Kind:=mgAlign;
      else Exit(SingleDisplay);
    end;
  end;
  Result:=TMeasuredMathBox.Create; Row:=0; Col:=0; First:=0; RowStart:=0; ColCount:=0;
  Spread:=(Kind in [mgAlign,mgGather]) or ((Kind=mgCases) and (Node.Parent<>nil) and (Node.Parent.Text<>'cases'));
  AlignedAt:=(LayoutKind=ekAlignAt) or ((Kind=mgAlign) and (Node.Parent<>nil) and (Node.Parent.Text='alignedat'));
  Grid:=nil; Rows:=nil; Side:=0; LineGap:=0; Line:=0;
  Axis:=MathSymbols(OuterLevel).Dimension(22,0.25)*FMathSize.ExactPoints(OuterLevel)*Scale;
  ColumnGap:=2*FStyles.BoxPoints(lmArrayColSep,Macros)*Scale;
  StrutAbove:=0; StrutBelow:=0;
  try
    case Kind of
      mgSmallMatrix:begin
        { amsgen scales the small-matrix skips in half-point steps. }
        X:=MathFontPoints(0);
        if X>20 then X:=1.5
        else X:=1+Sign(X-10)*(1-Power(0.97,Max(0,Ceil(2*Abs(X-10)-0.15259))));
        Line:=6*X*Scale; LineGap:=1.5*X*Scale;
        ColumnGap:=MeasureEm(FMathBaseSize)*5/18;
        Side:=MathSkip(RegistryLengths(Macros),3).Value*FMathSize.ExactPoints(OuterLevel)*
          MathSymbols(OuterLevel).Dimension(6,1)*Scale/(18*ScaledPointsPerPoint);
      end;
      mgSubarray:begin
        Font:=MathSymbols(1);
        Line:=(Font.Dimension(10,0.443731)+Font.Dimension(12,0.344841))*Em;
        LineGap:=3*ExtensionParameter(8,0.04);
      end;
    else
      X:=ClassBaseline(DocumentFontSize)*Scale;
      if Kind=mgCases then ColumnGap:=Em;
      if Spread then begin Line:=X; LineGap:=FStyles.BoxPoints(lmJot,Macros)*Scale; end
      else if Kind=mgCases then X:=X*1.2
      else X:=X*FStyles.ArrayStretch(Macros);
      if Kind=mgArray then Side:=ColumnGap/2;
      StrutAbove:=X*0.7; StrutBelow:=X*0.3;
      if not Spread then StrutAbove:=StrutAbove+FStyles.BoxPoints(lmExtraRowHeight,Macros)*Scale;
    end;
    for I:=0 to Node.Children.Count-1 do begin
      N:=TMathNode(Node.Children[I]);
      if (LayoutKind in RowEquations) and N.Intertext then begin AddIntertext; Continue; end;
      if (N.Kind=mkCommand) and (LayoutKind=ekMultline) then begin
        AllocateRow;
        if N.Text='\shoveleft' then Rows[Row].Shove:='l'
        else if N.Text='\shoveright' then Rows[Row].Shove:='r';
      end;
      if not N.GridSeparator then Continue;
      if N.Text='&' then begin FinishCell(I-1); First:=I+1; Inc(Col); end
      else begin FinishRow(I); RowSkip(N.Text); end;
    end;
    { An outer display has a final row even after an explicit break. Inner
      grids reserve an empty tail only while the caret occupies that cell. }
    if (Display<>nil) or (Row=0) or (Col>0) or ((ActiveGridTail>0) and (ActiveGridTail=Node.ID+1)) or
       not CellEmpty(Node.Children.Count) then FinishRow(Node.Children.Count);
    SetLength(Grid,ColCount); SetLength(Rows,Row);
    if Kind=mgArray then PlaceArrayColumns else PlaceColumns;
    Y:=0;
    for I:=0 to High(Rows) do begin
      if I=0 then Y:=Rows[I].Above+Rows[I].Lead
      else if Rows[I].Lead>0 then Y:=Y+Rows[I-1].Extra+Rows[I].Lead+Line
      else begin
        X:=Rows[I-1].Below+Rows[I].Above;
        if Spread and (X>Line+0.0001) then X:=X+Scale;
        Y:=Y+Rows[I-1].Extra+Max(Line,X+LineGap);
      end;
      Y:=Y-Min(0,Rows[I].TagOffset); Rows[I].Y:=Y;
      Y:=Y+Max(0,Rows[I].TagOffset);
    end;
    TotalHeight:=Y+Rows[High(Rows)].Below+Rows[High(Rows)].Extra;
    case Anchor of
      't':Base:=Rows[0].Y;
      'b':Base:=Y;
      else Base:=TotalHeight/2+Axis;
    end;
    Top:=Round(Base); Bottom:=Round(TotalHeight-Base);
    for I:=0 to Result.Children.Count-1 do begin
      B:=TDraftBox(Result.Children[I]);
      if B.Row<0 then begin B.Y:=-Round(Base); B.H:=Max(1,Round(TotalHeight)); Continue; end;
      if B.Col=TagColumn then begin
        if not LeftTags then B.X:=Round(Width)-B.W;
      end else if B.Col=TextColumn then begin
        Inc(B.Y,Round(Rows[B.Row].Y-Rows[B.Row].Lead-Line-Base)); Continue;
      end else if (LayoutKind=ekMultline) and (B.Col=0) then begin
        case Rows[B.Row].Shove of
          'l':B.X:=Round(LeftPad);
          'r':B.X:=Round(Width-RightPad-B.NaturalWidth);
          else if (B.Row=0) or (FlushLeft and (B.Row<High(Rows))) then B.X:=Round(LeftPad)
            else if B.Row=High(Rows) then B.X:=Round(Width-RightPad-B.NaturalWidth)
            else B.X:=Round((Width-B.NaturalWidth)/2);
        end;
      end else if FlushLeft and (Display<>nil) and (Kind=mgGather) then B.X:=Round(LeftPad)
      else if B.Col>=0 then with Grid[B.Col] do begin
        Y:=Width-B.NaturalWidth;
        case Align of
          'r':B.X:=Round(X+Y);
          'l':B.X:=Round(X);
          else B.X:=Round(X+Y/2);
        end;
      end;
      B.Y:=Round(Rows[B.Row].Y-Base)-B.Baseline;
      if B.Col=TagColumn then Inc(B.Y,Round(Rows[B.Row].TagOffset));
      Top:=Max(Top,-B.Y); Bottom:=Max(Bottom,B.Y+B.H);
    end;
    Result.OffsetChildren(0,Top); Result.Baseline:=Top; Result.H:=Max(1,Top+Bottom);
    Result.MeasureWidth(Width); TMeasuredMathBox(Result).MeasureVertical(Base,TotalHeight-Base);
    if Breakable and (Length(Rows)>1) then SplitDisplay;
  except Result.Free; raise; end;
end;
