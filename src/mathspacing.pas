unit MathSpacing;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses TeXDimensions;
type
  TSpaceKind=(skNone,skGlue,skKern,skProtected,skConditional,skIgnored);
  TParagraphAlignment=(paJustified,paCentered,paRaggedLeft,paRaggedRight);
  {$push}{$PACKENUM 1}
  TGlueOrder=(goNormal,goFi,goFil,goFill,goFilll);
  {$pop}
  TSpaceDimension=record Value:Double; Units:string; Order:TGlueOrder; end;
  THorizontalSpace=record Width,Stretch,Shrink:TSpaceDimension; Kind:TSpaceKind; Leader:Byte; end;
  TTeXGlue=packed record Width,Stretch,Shrink:Double; StretchOrder,ShrinkOrder:TGlueOrder; end;
  TParagraphSkip=(psLeft,psRight,psFinal);
  TTeXParagraphSkips=array[TParagraphSkip] of TTeXGlue;
  TTeXPenaltyKind=(ppClub,ppWidow,ppInterline,ppBroken,ppDisplay,
    lpPreTolerance,lpTolerance,lpLine,lpHyphen,lpExplicit,lpBinOp,lpRel,
    lpAdjacent,lpDoubleHyphen,lpFinalHyphen,lpLeftMin,lpRightMin,lpUpperCase);
  TTeXPenaltyMode=(pmHorizontal,pmVertical,pmCurrent);
  TTeXPenalties=array[TTeXPenaltyKind] of Integer;
  PTeXPenalties=^TTeXPenalties;
  TLayoutLength=(llMaxDepth,llTopSkip,llBaselineSkip,llLineSkip,llLineSkipLimit,llParSkip,llEmergencyStretch,llParIndent);
  TLayoutLengths=set of TLayoutLength;
  TParagraphLengths=packed record
    Width:array[llBaselineSkip..llParIndent] of Double;
    BaselineAssigned,IndentAssigned:Boolean;
  end;
  TInterlineSpacing=record Baseline,LineSkip,Limit:Single; end;
  TParagraphAlignmentState=record
    Mode:TParagraphAlignment;
    Skips:TTeXParagraphSkips;
    Penalties:TTeXPenalties;
    Lengths:TParagraphLengths;
    SuppressIndent:Boolean;
  end;
  TLineMeasure=record Indent,Width:Double; end;
  TLineMeasures=array of TLineMeasure;
  PParagraphShape=^TParagraphShape;
  TParagraphShape=record
    HangIndent:Double;
    HangAfter:Integer;
    Lines:TLineMeasures;
  end;
  TParagraphSkipAssignment=record
    Target,SourceRegister:TParagraphSkip;
    Add,CopyRegister,Negate:Boolean;
    Space:THorizontalSpace;
  end;
  TLayoutLengthAssignment=record
    Target:TLayoutLength;
    Space:THorizontalSpace;
    Add,Global:Boolean;
  end;
const
  DefaultPenalties:TTeXPenalties=(150,150,0,100,10000,100,200,10,50,50,700,500,10000,10000,5000,2,3,1);
  LayoutTargets:array[lmMaxDepth..lmParIndent] of TLayoutLength=
    (llMaxDepth,llTopSkip,llBaselineSkip,llLineSkip,llLineSkipLimit,llParSkip,llEmergencyStretch,llParIndent);
  SkipTargets:array[lmLeftSkip..lmParFillSkip] of TParagraphSkip=(psLeft,psRight,psFinal);
  JustifiedParagraphSkips:TTeXParagraphSkips=(
  (Width:0; Stretch:0; Shrink:0; StretchOrder:goNormal; ShrinkOrder:goNormal),
  (Width:0; Stretch:0; Shrink:0; StretchOrder:goNormal; ShrinkOrder:goNormal),
  (Width:0; Stretch:1; Shrink:0; StretchOrder:goFil; ShrinkOrder:goNormal));
  DefaultParagraphLengths:TParagraphLengths=(Width:(0,1,0,0,0,0); BaselineAssigned:False; IndentAssigned:False);
  ParagraphLengthRegisters:TLayoutLengths=[llBaselineSkip..llParIndent];
function ReadParagraphAlignment(const Command:string; out Alignment:TParagraphAlignment):Boolean;
function ReadBreakPenalty(const Source,Command:string; var Position:Integer;
  out Penalty:Integer; out Mode:TTeXPenaltyMode):Boolean;
function ReadPenaltySetting(const Source,Command:string; var Position:Integer;
  out Kind:TTeXPenaltyKind; out Value:Integer):Boolean;
function ReadTextLineBreak(const Source,Command:string; var Position:Integer;
  out Space:THorizontalSpace; out KeepNext:Boolean; Lengths:PLengthContext=nil):Boolean;
procedure SetParagraphPenalty(var State:TParagraphAlignmentState; Kind:TTeXPenaltyKind;
  Value:Integer; const Command:string; Em:Double);
function DefaultParagraphAlignment(Presentation:Boolean=False):TParagraphAlignmentState;
procedure SetParagraphAlignment(var State:TParagraphAlignmentState; Mode:TParagraphAlignment);
function ParagraphAlignmentKey(const State:TParagraphAlignmentState):QWord;
procedure SetSpaceValue(var Space:THorizontalSpace; const Amount:TTeXQuantity);
function HasParagraphSkips(const Source:string):Boolean;
function ShapeAssignment(const Command:string):Boolean;
function LineMeasure(const Shape:TParagraphShape; Line:Integer; Width,Scale:Double):TLineMeasure;
function ReadParagraphShape(const Source,Command:string; var Position:Integer;
  Lengths:PLengthContext; Shape:PParagraphShape=nil; HSize:PDouble=nil):Boolean;
function ReadParagraphSkipAssignment(const Source,Command:string; var Position:Integer;
  var Assignment:TParagraphSkipAssignment; const Engine:string; Lengths:PLengthContext=nil):Boolean;
function HasParagraphLengths(const Source:string):Boolean;
function SpacingAssignment(const Command:string):Boolean;
function ReadLayoutLengthAssignment(const Source,Command:string; var Position:Integer;
  var Assignment:TLayoutLengthAssignment; Targets:TLayoutLengths; const Engine:string=''; Lengths:PLengthContext=nil):Boolean;
function ReadLiteralDimension(const Source:string; out Dimension:TSpaceDimension; Lengths:PLengthContext=nil):Boolean;
procedure CopyParagraphLength(var Dest:TParagraphLengths; const Source:TParagraphLengths; Target:TLayoutLength);
function InterlineGlue(const Spacing:TInterlineSpacing; PreviousDepth,Height:Double):Double; inline;
procedure ApplyParagraphSkip(var State:TParagraphAlignmentState; const Assignment:TParagraphSkipAssignment;
  const Glue:TTeXGlue);
function GlueInPoints(const Space:THorizontalSpace; Em,Ex:Double):TTeXGlue;
function GlueInPixels(const Glue:TTeXGlue; PointPixels:Double; Paragraph:Boolean=True):TTeXGlue;
function SpaceKind(const Command:string):TSpaceKind;
function SourceSpaceKind(const Source:string):TSpaceKind;
function ReadSpacePrimitive(const Source,Command:string; var Position:Integer;
  out Space:THorizontalSpace; const Engine:string=''; Lengths:PLengthContext=nil):Boolean;
function ReadHorizontalSpace(const Source:string; out Space:THorizontalSpace; const Engine:string='';
  Lengths:PLengthContext=nil; MathMode:Boolean=False):Boolean;
function ReadMathSpace(const Source:string; out Width:Double; out Units:string):Boolean;
function ReadVerticalSkip(const Source,Command:string; var Position:Integer;
  var Space:THorizontalSpace; const Engine:string=''; Lengths:PLengthContext=nil):Boolean;
function ReadVerticalSpace(const Source:string; out Width:Double; out Units:string):Boolean;
function SpaceSource(Width:Double; const Units:string; const Original:string=''):string;
function SpacePixels(const Dimension:TSpaceDimension; Em,MathEm,Points:Double;
  Quad:Double=1; Ex:Double=0.430556):Double;
implementation
uses SysUtils, Math, TeXMacros;
const MaxTeXPoints=16384;
function ReadParagraphAlignment(const Command:string; out Alignment:TParagraphAlignment):Boolean;
begin
  case Command of
    'centering':Alignment:=paCentered;
    'raggedleft':Alignment:=paRaggedLeft;
    'raggedright':Alignment:=paRaggedRight;
    else Exit(False);
  end;
  Result:=True;
end;
function ReadPenaltyValue(const Source:string; var Position:Integer; out Value:Integer):Boolean;
var P,Start,Code:Integer; Negative:Boolean;
begin
  P:=Position; SkipTeXSpace(Source,P); Negative:=False;
  while (P<=Length(Source)) and (Source[P] in ['+','-']) do begin
    if Source[P]='-' then Negative:=not Negative;
    Inc(P); SkipTeXSpace(Source,P);
  end;
  if Copy(Source,P,1)='\' then begin
    case ReadTeXCommand(Source,P) of
      '@M':Value:=10000;
      'z@':Value:=0;
      else Exit(False);
    end;
  end else begin
    Start:=P;
    while (P<=Length(Source)) and (Source[P] in ['0'..'9']) do Inc(P);
    if P=Start then Exit(False);
    Val(Copy(Source,Start,P-Start),Value,Code);
    if Code<>0 then Exit(False);
  end;
  if Negative then Value:=-Value;
  if (P<=Length(Source)) and (Source[P] in [' ',#9,#10,#13]) then Inc(P);
  Position:=P; Result:=True;
end;
function ReadPenaltyRank(const Source:string; var Position:Integer; out Rank:Integer):Boolean;
var P:Integer; Digits:string;
begin
  Rank:=4; P:=Position; SkipTeXSpace(Source,P);
  if Copy(Source,P,1)<>'[' then Exit(True);
  Digits:=ReadTeXGroup(Source,P,'[',']');
  Result:=(Copy(Source,P-1,1)=']') and TryStrToInt(Trim(Digits),Rank) and (Rank>=0) and (Rank<=4);
  if Result then Position:=P;
end;
function ReadPenaltySetting(const Source,Command:string; var Position:Integer;
  out Kind:TTeXPenaltyKind; out Value:Integer):Boolean;
const DisplayRanks:array[0..4] of Integer=(10000,9999,6999,2999,0);
var P:Integer;
begin
  case Command of
    'allowdisplaybreaks':begin
      Kind:=ppDisplay;
      if not ReadPenaltyRank(Source,Position,P) then Exit(False);
      Value:=DisplayRanks[P]; Exit(True);
    end;
    'interdisplaylinepenalty':Kind:=ppDisplay;
    'clubpenalty':Kind:=ppClub;
    'widowpenalty':Kind:=ppWidow;
    'interlinepenalty','samepage':Kind:=ppInterline;
    'brokenpenalty':Kind:=ppBroken;
    'pretolerance':Kind:=lpPreTolerance;
    'tolerance','sloppy','fussy':Kind:=lpTolerance;
    'linepenalty':Kind:=lpLine;
    'hyphenpenalty':Kind:=lpHyphen;
    'exhyphenpenalty':Kind:=lpExplicit;
    'binoppenalty':Kind:=lpBinOp;
    'relpenalty':Kind:=lpRel;
    'adjdemerits':Kind:=lpAdjacent;
    'doublehyphendemerits':Kind:=lpDoubleHyphen;
    'finalhyphendemerits':Kind:=lpFinalHyphen;
    'lefthyphenmin':Kind:=lpLeftMin;
    'righthyphenmin':Kind:=lpRightMin;
    'uchyph':Kind:=lpUpperCase;
    else Exit(False);
  end;
  case Command of
    'samepage':begin Value:=10000; Exit(True); end;
    'sloppy':begin Value:=9999; Exit(True); end;
    'fussy':begin Value:=200; Exit(True); end;
  end;
  P:=Position; SkipTeXSpace(Source,P);
  if Copy(Source,P,1)='=' then Inc(P);
  Result:=ReadPenaltyValue(Source,P,Value);
  if Result then Position:=P;
end;
function ReadBreakPenalty(const Source,Command:string; var Position:Integer;
  out Penalty:Integer; out Mode:TTeXPenaltyMode):Boolean;
const Ranks:array[0..4] of Integer=(0,51,151,301,10000);
var Rank:Integer;
begin
  Mode:=pmCurrent;
  case Command of
    'linebreak','nolinebreak','pagebreak','nopagebreak','displaybreak':begin
      if (Command='linebreak') or (Command='nolinebreak') then Mode:=pmHorizontal else Mode:=pmVertical;
      if not ReadPenaltyRank(Source,Position,Rank) then Exit(False);
      Penalty:=Ranks[Rank]; if Command[1]<>'n' then Penalty:=-Penalty;
    end;
    'columnbreak','newcolumn':begin
      Mode:=pmVertical; Rank:=4;
      if (Command='columnbreak') and not ReadPenaltyRank(Source,Position,Rank) then Exit(False);
      case Rank of
        0:Penalty:=-1000;
        4:Penalty:=-10000;
        else Penalty:=-3333*Rank;
      end;
    end;
    'break':Penalty:=-10000;
    'nobreak':Penalty:=10000;
    'allowbreak':Penalty:=0;
    'penalty':begin
      if not ReadPenaltyValue(Source,Position,Penalty) then Exit(False);
      Penalty:=EnsureRange(Penalty,-10000,10000);
    end;
    else Exit(False);
  end;
  Result:=True;
end;
procedure SetParagraphPenalty(var State:TParagraphAlignmentState; Kind:TTeXPenaltyKind;
  Value:Integer; const Command:string; Em:Double);
begin
  State.Penalties[Kind]:=Value;
  case Command of
    'sloppy':State.Lengths.Width[llEmergencyStretch]:=3*Em;
    'fussy':State.Lengths.Width[llEmergencyStretch]:=0;
  end;
end;
function DefaultParagraphAlignment(Presentation:Boolean):TParagraphAlignmentState;
begin
  Result.Mode:=paJustified; Result.Skips:=JustifiedParagraphSkips; Result.Penalties:=DefaultPenalties;
  Result.Lengths:=DefaultParagraphLengths;
  Result.SuppressIndent:=False;
  if Presentation then SetParagraphAlignment(Result,paRaggedRight);
end;
procedure SetParagraphAlignment(var State:TParagraphAlignmentState; Mode:TParagraphAlignment);
begin
  State.Mode:=Mode;
  State.Skips[psLeft]:=Default(TTeXGlue);
  State.Skips[psRight]:=Default(TTeXGlue);
  if Mode in [paCentered,paRaggedLeft] then State.Skips[psLeft]:=JustifiedParagraphSkips[psFinal];
  if Mode in [paCentered,paRaggedRight] then State.Skips[psRight]:=JustifiedParagraphSkips[psFinal];
  if Mode=paJustified then State.Skips[psFinal]:=JustifiedParagraphSkips[psFinal]
  else if Mode in [paCentered,paRaggedLeft] then State.Skips[psFinal]:=Default(TTeXGlue);
end;
function ParagraphAlignmentKey(const State:TParagraphAlignmentState):QWord;
var Key:QWord;
  {$push}{$Q-}{$R-}
  procedure Hash(P:PByte; Count:Integer);
  var I:Integer;
  begin
    for I:=1 to Count do begin Key:=(Key xor P^)*QWord(1099511628211); Inc(P); end;
  end;
  {$pop}
begin
  Key:=QWord(14695981039346656037) xor Ord(State.Mode);
  Hash(@State.Skips,SizeOf(State.Skips));
  Hash(@State.Penalties,SizeOf(State.Penalties));
  Hash(@State.Lengths,SizeOf(State.Lengths)); Result:=Key;
end;
function HasParagraphLengths(const Source:string):Boolean;
begin
  Result:=(Pos('\baselineskip',Source)>0) or (Pos('\lineskip',Source)>0) or
    (Pos('\parskip',Source)>0) or (Pos('\parindent',Source)>0) or
    (Pos('\emergencystretch',Source)>0) or (Pos('\sloppy',Source)>0) or (Pos('\fussy',Source)>0);
end;
function SpacingAssignment(const Command:string):Boolean;
var Metric:TLengthMetric;
begin
  case Command of
    'global','setlength','addtolength','advance','multiply','divide':Result:=True;
    else Result:=LayoutMetric(Command,Metric);
  end;
end;
procedure CopyParagraphLength(var Dest:TParagraphLengths; const Source:TParagraphLengths; Target:TLayoutLength);
begin
  Dest.Width[Target]:=Source.Width[Target];
  if Target=llBaselineSkip then Dest.BaselineAssigned:=Source.BaselineAssigned;
  if Target=llParIndent then Dest.IndentAssigned:=Source.IndentAssigned;
end;
function InterlineGlue(const Spacing:TInterlineSpacing; PreviousDepth,Height:Double):Double;
begin
  { tex.web, append_to_vlist }
  Result:=Spacing.Baseline-PreviousDepth-Height;
  if Result<Spacing.Limit then Result:=Spacing.LineSkip;
end;
function HasParagraphSkips(const Source:string):Boolean;
begin
  Result:=(Pos('\leftskip',Source)>0) or (Pos('\rightskip',Source)>0) or (Pos('\parfillskip',Source)>0);
end;
function SpaceKind(const Command:string):TSpaceKind;
begin
  case Command of
    'kern','mkern','enspace':Result:=skKern;
    'hspace*','hrulefill','dotfill':Result:=skProtected;
    'nonscript':Result:=skConditional;
    'space','relax','protect':Result:=skIgnored;
    ',','thinspace',':','>','medspace',';','thickspace','!','negthinspace','negmedspace','negthickspace',
    'quad','qquad','enskip',' ','newblock','hspace','mspace','hskip','mskip','hfil','hfill','hss','hfilneg':Result:=skGlue;
    else Result:=skNone;
  end;
end;
function SourceSpaceKind(const Source:string):TSpaceKind;
var P:Integer; Command:string;
begin
  if (Source='') or (Source[1]<>'\') then Exit(skNone);
  P:=1; Command:=ReadTeXCommand(Source,P);
  if (Command='hspace') and (Copy(Source,P,1)='*') then Exit(skProtected);
  Result:=SpaceKind(Command);
end;
function ReadSpaceDimension(const Source:string; var Position:Integer; Mu:Boolean;
  out Dimension:TSpaceDimension; Infinite:Boolean=False; const Engine:string=''; CTeXUnits:Boolean=False):Boolean;
var P,A,Q,Whole,Fraction:Integer; Negative,HasCoefficient:Boolean; F:TFormatSettings; Points:Double;
begin
  Dimension:=Default(TSpaceDimension); P:=Position;
  if P<1 then Exit(False);
  Negative:=ReadTeXSign(Source,P)<0;
  A:=P; HasCoefficient:=ReadTeXFactor(Source,P,Whole,Fraction,True);
  if HasCoefficient then begin
    if Fraction=0 then Dimension.Value:=Whole
    else begin
      F:=DefaultFormatSettings; F.DecimalSeparator:='.';
      if not TryStrToFloat(StringReplace(Copy(Source,A,P-A),',','.',[]),Dimension.Value,F) then Exit(False);
    end;
  end else Dimension.Value:=1;
  if Negative then Dimension.Value:=-Dimension.Value;
  SkipTeXSpace(Source,P);
  if CTeXUnits and (Copy(Source,P,5)='\ccwd') then begin
    Q:=P;
    if (ReadTeXCommand(Source,Q)='ccwd') and (Abs(Dimension.Value)<MaxTeXPoints) then begin
      Dimension.Units:='ccwd'; Position:=Q; Exit(True);
    end;
  end;
  if not HasCoefficient then Exit(False);
  if Infinite then begin
    if SameText(Copy(Source,P,3),'fil') then begin Inc(P,3); Dimension.Order:=goFil; end
    else if ((Engine='') or SameText(Engine,'lualatex')) and SameText(Copy(Source,P,2),'fi') then begin
      Inc(P,2); Dimension.Order:=goFi;
    end;
  end;
  if Dimension.Order<>goNormal then begin
    if Abs(Dimension.Value)>=MaxTeXPoints then Exit(False);
    while Dimension.Order<goFilll do begin
      Q:=P; SkipTeXSpace(Source,Q);
      if (Q>Length(Source)) or not (Source[Q] in ['l','L']) then Break;
      Inc(Dimension.Order); P:=Q+1;
    end;
    Position:=P; Exit(True);
  end;
  if not Mu and SameText(Copy(Source,P,4),'true') then begin Inc(P,4); SkipTeXSpace(Source,P); end;
  Dimension.Units:=LowerCase(Copy(Source,P,2));
  if Dimension.Units='sp' then begin
    if Whole>MaxTeXDimension then Exit(False);
    Dimension.Value:=Whole; if Negative then Dimension.Value:=-Dimension.Value;
  end
  else if Abs(Dimension.Value)>=MaxTeXPoints then Exit(False);
  if Mu then Result:=Dimension.Units='mu' else begin
    Points:=UnitPoints(Dimension.Units);
    Result:=((Points>0) and (Abs(Dimension.Value)*Points<MaxTeXPoints)) or
      (Dimension.Units='em') or (Dimension.Units='ex');
  end;
  if Result then Position:=P+2;
end;
function DimensionInSP(const Dim:TSpaceDimension):Integer;
var N,D:Integer; Magnitude:Int64;
begin
  if Dim.Units='sp' then Exit(Trunc(Dim.Value));
  { TeX rounds the decimal fraction before applying the unit ratio. }
  UnitRatio(Dim.Units,N,D);
  Magnitude:=Trunc(Abs(Dim.Value)*ScaledPointsPerPoint+0.5)*N div D;
  Result:=Min(Magnitude,Int64(MaxTeXPoints)*ScaledPointsPerPoint);
  if Dim.Value<0 then Result:=-Result;
end;
function ReadGlueTail(const Source:string; var Position:Integer; Mu:Boolean;
  var Space:THorizontalSpace; const Engine:string):Boolean;
var P:Integer;
begin
  P:=Position; SkipTeXSpace(Source,P);
  if SameText(Copy(Source,P,4),'plus') then begin
    Inc(P,4); if not ReadSpaceDimension(Source,P,Mu,Space.Stretch,True,Engine) then Exit(False);
    Position:=P; SkipTeXSpace(Source,P);
  end;
  if SameText(Copy(Source,P,5),'minus') then begin
    Inc(P,5); if not ReadSpaceDimension(Source,P,Mu,Space.Shrink,True,Engine) then Exit(False);
    Position:=P;
  end;
  Result:=True;
end;
procedure SetSpaceValue(var Space:THorizontalSpace; const Amount:TTeXQuantity);
  procedure SetDimension(var Dim:TSpaceDimension; Scaled:Integer; Order:Byte);
  begin
    Dim.Order:=TGlueOrder(Order); Dim.Value:=Scaled/ScaledPointsPerPoint;
    if Order<>0 then Dim.Units:='' else if Amount.Kind=qMathGlue then Dim.Units:='mu' else Dim.Units:='pt';
  end;
begin
  SetDimension(Space.Width,Amount.Value,0);
  SetDimension(Space.Stretch,Amount.Stretch,Amount.StretchOrder);
  SetDimension(Space.Shrink,Amount.Shrink,Amount.ShrinkOrder);
end;
function ReadSpaceValue(const Source:string; var Position:Integer; Mu,Kern:Boolean; var Space:THorizontalSpace;
  const Engine:string; Lengths:PLengthContext; CTeXUnits:Boolean=False):Boolean;
var P:Integer; Kind:TQuantityKind; Amount:TTeXQuantity; Context:TLengthContext;
begin
  P:=Position;
  if ReadSpaceDimension(Source,P,Mu,Space.Width,False,Engine,CTeXUnits) and
     (Kern or ReadGlueTail(Source,P,Mu,Space,Engine)) then begin Position:=P; Exit(True); end;
  if Mu then Kind:=qMathGlue else if Kern then Kind:=qDimension else Kind:=qGlue;
  if Lengths<>nil then Context:=Lengths^ else Context:=Default(TLengthContext);
  Context.Engine:=Engine;
  if not ReadTeXQuantity(Source,Position,Context,Kind,Amount) then Exit(False);
  SetSpaceValue(Space,Amount);
  Result:=True;
end;
function ReadLiteralDimension(const Source:string; out Dimension:TSpaceDimension; Lengths:PLengthContext):Boolean;
var P:Integer; Space:THorizontalSpace;
begin
  P:=1;
  Result:=ReadSpaceValue(Source,P,False,True,Space,'',Lengths,True); Dimension:=Space.Width;
  if not Result then Exit;
  SkipTeXSpace(Source,P); Result:=P>Length(Source);
end;
function ReadTextLineBreak(const Source,Command:string; var Position:Integer;
  out Space:THorizontalSpace; out KeepNext:Boolean; Lengths:PLengthContext):Boolean;
var P,Q:Integer; Argument:string;
begin
  Space:=Default(THorizontalSpace); KeepNext:=False;
  if Command='newline' then Exit(True);
  if Command<>'\' then Exit(False);
  P:=Position; SkipTeXSpace(Source,P);
  if Copy(Source,P,1)='*' then begin KeepNext:=True; Inc(P); Position:=P; SkipTeXSpace(Source,P); end;
  if Copy(Source,P,1)='[' then begin
    Argument:=ReadTeXGroup(Source,P,'[',']');
    if Copy(Source,P-1,1)<>']' then Exit(False);
    Position:=P; Q:=1;
    if ReadSpaceValue(Argument,Q,False,False,Space,'',Lengths) then
      SkipTeXSpace(Argument,Q);
    if Q<=Length(Argument) then Space:=Default(THorizontalSpace);
  end;
  Result:=True;
end;
function ParagraphSkip(const Command:string; out Kind:TParagraphSkip):Boolean;
var Metric:TLengthMetric;
begin
  Result:=LayoutMetric(Command,Metric) and (Metric in [lmLeftSkip..lmParFillSkip]);
  if Result then Kind:=SkipTargets[Metric];
end;
function ReadSkipTarget(const Source,Command:string; var Position:Integer; out Name:string;
  out Add,Braced:Boolean):Boolean;
begin
  Name:=Command; Add:=False; Braced:=False;
  case Command of
    'setlength','addtolength','advance':begin
      Add:=Command<>'setlength'; SkipTeXSpace(Source,Position);
      if (Command<>'advance') and (Copy(Source,Position,1)='{') then begin
        Name:=Trim(ReadTeXGroup(Source,Position,'{','}'));
        if Copy(Name,1,1)<>'\' then Exit(False);
        Name:=Copy(Name,2,MaxInt);
      end else Name:=ReadTeXCommand(Source,Position);
      SkipTeXSpace(Source,Position);
      if Command='advance' then begin
        if SameText(Copy(Source,Position,2),'by') then Inc(Position,2);
      end else Braced:=Copy(Source,Position,1)='{';
    end;
    else begin
      SkipTeXSpace(Source,Position);
      if Copy(Source,Position,1)='=' then Inc(Position);
    end;
  end;
  Result:=Name<>'';
end;
function ShapeAssignment(const Command:string):Boolean;
begin
  case Command of
    'hsize','hangindent','hangafter','parshape','setlength','addtolength','advance':Result:=True;
    else Result:=False;
  end;
end;
function LineMeasure(const Shape:TParagraphShape; Line:Integer; Width,Scale:Double):TLineMeasure;
begin
  { TeX repeats the final pair in a parshape. A negative hangafter
    shortens the first lines and a negative hangindent shifts the right edge. }
  if Shape.Lines<>nil then begin
    Result:=Shape.Lines[Min(Line,High(Shape.Lines))];
    Result.Indent:=Result.Indent*Scale; Result.Width:=Result.Width*Scale;
  end else if (Shape.HangIndent<>0) and ((Line<Abs(Int64(Shape.HangAfter)))=(Shape.HangAfter<0)) then begin
    Result.Width:=Width-Abs(Shape.HangIndent)*Scale; Result.Indent:=Max(0,Shape.HangIndent)*Scale;
  end else begin Result.Width:=Width; Result.Indent:=0; end;
end;
function ReadParagraphShape(const Source,Command:string; var Position:Integer;
  Lengths:PLengthContext; Shape:PParagraphShape; HSize:PDouble):Boolean;
var At,I,Count:Integer; Amount:TTeXQuantity; Context:TLengthContext;
    Lines:TLineMeasures; Add,Braced:Boolean; Name:string;
    Measure:TLineMeasure;
  function Dimension(out Points:Double):Boolean;
  begin
    Result:=ReadTeXQuantity(Source,At,Context,qDimension,Amount);
    if Result then Points:=Amount.Value/ScaledPointsPerPoint;
  end;
begin
  if not ShapeAssignment(Command) then Exit(False);
  At:=Position;
  if not ReadSkipTarget(Source,Command,At,Name,Add,Braced) or
     ((Name<>'hangindent') and (Name<>'hsize') and (Command<>'hangafter') and (Command<>'parshape')) then Exit(False);
  if Lengths<>nil then Context:=Lengths^ else Context:=FontLengths(10,345);
  if Braced then Inc(At);
  if (Name='hangindent') or (Name='hsize') then begin
    if not Dimension(Measure.Indent) then Exit(False);
    if Braced then begin
      SkipTeXSpace(Source,At);
      if Copy(Source,At,1)<>'}' then Exit(False);
      Inc(At);
    end;
    if Name='hsize' then begin
      if HSize<>nil then begin
        if Add then Measure.Indent+=HSize^;
        HSize^:=Measure.Indent;
      end;
    end else if Shape<>nil then begin
      if Add then Measure.Indent:=Measure.Indent+Shape^.HangIndent;
      Shape^.HangIndent:=Measure.Indent;
    end;
  end else begin
    if not ReadTeXQuantity(Source,At,Context,qInteger,Amount) then Exit(False);
    if Name='hangafter' then begin
      if Shape<>nil then Shape^.HangAfter:=Amount.Value;
    end else begin
      Count:=Max(0,Amount.Value); Lines:=nil;
      if Count>(Length(Source)-At+1) div 2 then Exit(False);
      { Collect complete pairs before changing the shape in effect. }
      for I:=0 to Count-1 do begin
        if not Dimension(Measure.Indent) or not Dimension(Measure.Width) then Exit(False);
        if Shape<>nil then begin
          if I=Length(Lines) then SetLength(Lines,Min(Count,Max(8,I*2)));
          Lines[I]:=Measure;
        end;
      end;
      if Shape<>nil then Shape^.Lines:=Lines;
    end;
  end;
  if not Braced then while (At<=Length(Source)) and (Source[At] in [' ',#9]) do Inc(At);
  Position:=At; Result:=True;
end;
function ReadParagraphSkipAssignment(const Source,Command:string; var Position:Integer;
  var Assignment:TParagraphSkipAssignment; const Engine:string; Lengths:PLengthContext):Boolean;
var P,Q,ValueStart:Integer; Name,Value:string; Braced:Boolean;
  function GlueValue(const Text:string; var At:Integer):Boolean;
  var R:Integer; Negative:Boolean; RegisterName:string;
  begin
    R:=At; SkipTeXSpace(Text,R); Negative:=False;
    while (R<=Length(Text)) and (Text[R] in ['+','-']) do begin
      if Text[R]='-' then Negative:=not Negative;
      Inc(R); SkipTeXSpace(Text,R);
    end;
    RegisterName:=ReadTeXCommand(Text,R);
    Assignment.CopyRegister:=ParagraphSkip(RegisterName,Assignment.SourceRegister);
    if Assignment.CopyRegister or (RegisterName='z@skip') or (RegisterName='@flushglue') then begin
      if RegisterName='@flushglue' then begin
        Assignment.Space.Stretch.Value:=1; Assignment.Space.Stretch.Order:=goFil;
      end;
      Assignment.Negate:=Negative; At:=R; Exit(True);
    end;
    Result:=ReadSpaceValue(Text,At,False,False,Assignment.Space,Engine,Lengths);
  end;
begin
  case Command of
    'leftskip','rightskip','parfillskip','setlength','addtolength','advance':;
    else Exit(False);
  end;
  Assignment:=Default(TParagraphSkipAssignment); P:=Position; Braced:=False;
  if not ReadSkipTarget(Source,Command,P,Name,Assignment.Add,Braced) or
    not ParagraphSkip(Name,Assignment.Target) then Exit(False);
  if Braced then begin
    ValueStart:=P; Value:=ReadTeXGroup(Source,P,'{','}'); Q:=1;
    if (P<=ValueStart+1) or (Copy(Source,P-1,1)<>'}') or not GlueValue(Value,Q) then Exit(False);
    SkipTeXSpace(Value,Q); if Q<=Length(Value) then Exit(False);
  end else begin
    if not GlueValue(Source,P) then Exit(False);
    while (P<=Length(Source)) and (Source[P] in [' ',#9]) do Inc(P);
  end;
  Position:=P; Result:=True;
end;
function ReadLayoutLengthAssignment(const Source,Command:string; var Position:Integer;
  var Assignment:TLayoutLengthAssignment; Targets:TLayoutLengths; const Engine:string; Lengths:PLengthContext):Boolean;
var P,Opening:Integer; Cmd,Name,Value:string; Braced,Scale:Boolean; Metric:TLengthMetric;
    Amount,Factor:TTeXQuantity;
begin
  P:=Position; Cmd:=Command;
  if Cmd='global' then begin SkipTeXSpace(Source,P); Cmd:=ReadTeXCommand(Source,P); end;
  if not SpacingAssignment(Cmd) then Exit(False);
  Assignment:=Default(TLayoutLengthAssignment); Assignment.Global:=Command='global';
  Scale:=(Cmd='multiply') or (Cmd='divide');
  if Scale then begin
    if (Lengths=nil) or not ReadSkipTarget(Source,'advance',P,Name,Assignment.Add,Braced) then Exit(False);
    Assignment.Add:=False;
  end else if not ReadSkipTarget(Source,Cmd,P,Name,Assignment.Add,Braced) then Exit(False);
  if not LayoutMetric(Name,Metric) or (Metric>lmParIndent) then Exit(False);
  Assignment.Target:=LayoutTargets[Metric];
  if not (Assignment.Target in Targets) then Exit(False);
  if Scale then begin
    if not Lengths^.Resolve(Name,Source,P,Amount) or
       not ReadTeXQuantity(Source,P,Lengths^,qInteger,Factor) then Exit(False);
    if Cmd='multiply' then Result:=ScaleQuantity(Amount,Factor.Value,1)
    else Result:=ScaleQuantity(Amount,1,Factor.Value,True);
    if Result then SetSpaceValue(Assignment.Space,Amount);
  end else if not (Assignment.Target in [llMaxDepth,llLineSkipLimit,llParIndent,llEmergencyStretch]) then begin
    if Braced then Result:=ReadVerticalSkip(Source,'vspace',P,Assignment.Space,Engine,Lengths)
    else Result:=ReadVerticalSkip(Source,'vskip',P,Assignment.Space,Engine,Lengths);
  end else if Braced then begin
    Opening:=P; Value:=ReadTeXGroup(Source,P,'{','}');
    Result:=(P>Opening+1) and (Copy(Source,P-1,1)='}') and ReadLiteralDimension(Value,Assignment.Space.Width,Lengths);
  end else Result:=ReadSpaceValue(Source,P,False,True,Assignment.Space,Engine,Lengths,True);
  if not Result then Exit;
  if not Braced then while (P<=Length(Source)) and (Source[P] in [' ',#9]) do Inc(P);
  Position:=P;
end;
procedure ApplyParagraphSkip(var State:TParagraphAlignmentState; const Assignment:TParagraphSkipAssignment;
  const Glue:TTeXGlue);
var Value,Previous:TTeXGlue;
  procedure AddFlex(var Amount:Double; var Order:TGlueOrder; Delta:Double; DeltaOrder:TGlueOrder);
  begin
    if Delta=0 then Exit;
    if (Amount=0) or (Order<DeltaOrder) then begin Amount:=Delta; Order:=DeltaOrder; end
    else if Order=DeltaOrder then Amount:=Amount+Delta;
    if Amount=0 then Order:=goNormal;
  end;
begin
  if Assignment.CopyRegister then Value:=State.Skips[Assignment.SourceRegister] else Value:=Glue;
  if Assignment.Negate then begin
    Value.Width:=-Value.Width; Value.Stretch:=-Value.Stretch; Value.Shrink:=-Value.Shrink;
  end;
  if Assignment.Add then begin
    Previous:=State.Skips[Assignment.Target]; Previous.Width:=Previous.Width+Value.Width;
    AddFlex(Previous.Stretch,Previous.StretchOrder,Value.Stretch,Value.StretchOrder);
    AddFlex(Previous.Shrink,Previous.ShrinkOrder,Value.Shrink,Value.ShrinkOrder);
    Value:=Previous;
  end;
  State.Skips[Assignment.Target]:=Value;
end;
function GlueInPoints(const Space:THorizontalSpace; Em,Ex:Double):TTeXGlue;
  function Points(const Dim:TSpaceDimension):Double;
  var Factor:Double;
  begin
    if Dim.Order<>goNormal then Factor:=1
    else case Dim.Units of
      'em':Factor:=Em;
      'ex':Factor:=Ex;
      else Exit(DimensionInSP(Dim)/ScaledPointsPerPoint);
    end;
    Result:=Round(EnsureRange(Dim.Value*Factor,-MaxTeXPoints,MaxTeXPoints)*ScaledPointsPerPoint)/ScaledPointsPerPoint;
  end;
begin
  Result.Width:=Points(Space.Width); Result.Stretch:=Points(Space.Stretch); Result.Shrink:=Points(Space.Shrink);
  Result.StretchOrder:=Space.Stretch.Order; Result.ShrinkOrder:=Space.Shrink.Order;
  if Result.Stretch=0 then Result.StretchOrder:=goNormal;
  if Result.Shrink=0 then Result.ShrinkOrder:=goNormal;
end;
function GlueInPixels(const Glue:TTeXGlue; PointPixels:Double; Paragraph:Boolean):TTeXGlue;
begin
  Result:=Glue; Result.Width:=Glue.Width*PointPixels;
  if Glue.StretchOrder=goNormal then Result.Stretch:=Glue.Stretch*PointPixels;
  { TeX reports infinite shrink in a paragraph and recovers with finite shrink. }
  if Paragraph or (Glue.ShrinkOrder=goNormal) then begin
    Result.Shrink:=Glue.Shrink*PointPixels; Result.ShrinkOrder:=goNormal;
  end;
end;
function ReadSpacePrimitive(const Source,Command:string; var Position:Integer;
  out Space:THorizontalSpace; const Engine:string; Lengths:PLengthContext):Boolean;
var P:Integer; Mu:Boolean;
begin
  Space:=Default(THorizontalSpace);
  case Command of
    'kern','mkern':Space.Kind:=skKern;
    'hskip','mskip':Space.Kind:=skGlue;
    else Exit(False);
  end;
  P:=Position; Mu:=Command[1]='m';
  Result:=ReadSpaceValue(Source,P,Mu,Space.Kind=skKern,Space,Engine,Lengths);
  if Result then Position:=P;
end;
function SpacePixels(const Dimension:TSpaceDimension; Em,MathEm,Points,Quad,Ex:Double):Double;
begin
  if Dimension.Value=0 then Exit(0);
  if Dimension.Order<>goNormal then Exit(Dimension.Value);
  case Dimension.Units of
    'mu':Exit(Dimension.Value*MathEm/18);
    'em':Exit(Dimension.Value*Em*Quad);
    'ex':Exit(Dimension.Value*Em*Ex);
  end;
  Result:=Dimension.Value*UnitPoints(Dimension.Units)*Em/Max(1,Points);
end;
function ReadFillArgument(const Source:string; out Stretch:TSpaceDimension):Boolean;
var P:Integer; Command:string; F:TFormatSettings;
begin
  Stretch:=Default(TSpaceDimension); Stretch.Value:=1; Stretch.Order:=goFill;
  P:=1; SkipTeXSpace(Source,P); Command:=ReadTeXCommand(Source,P);
  case Command of
    'fill':;
    'stretch':begin
      F:=DefaultFormatSettings; F.DecimalSeparator:='.';
      if not TryStrToFloat(ReadTeXGroup(Source,P,'{','}'),Stretch.Value,F) or IsNan(Stretch.Value) or
        IsInfinite(Stretch.Value) or (Abs(Stretch.Value)>=MaxTeXPoints) then Exit(False);
    end;
    else Exit(False);
  end;
  SkipTeXSpace(Source,P); Result:=P>Length(Source);
end;
function ReadHorizontalSpace(const Source:string; out Space:THorizontalSpace; const Engine:string;
  Lengths:PLengthContext; MathMode:Boolean):Boolean;
var P,Q:Integer; Cmd,Value:string; Fill:TSpaceDimension;
  procedure MuSpace(Width:Integer);
  var Amount:TTeXQuantity;
  begin
    if not MathMode then begin Space.Width.Value:=Width; Exit; end;
    Amount:=MathSkip(Lengths,Abs(Width));
    if Width<0 then ScaleQuantity(Amount,-1,1);
    SetSpaceValue(Space,Amount);
  end;
begin
  P:=1; Cmd:=ReadTeXCommand(Source,P);
  if ReadSpacePrimitive(Source,Cmd,P,Space,Engine,Lengths) then begin SkipTeXSpace(Source,P); Exit(P>Length(Source)); end;
  Space:=Default(THorizontalSpace); Space.Kind:=SpaceKind(Cmd); Space.Width.Units:='mu';
  case Cmd of
    ',','thinspace':MuSpace(3);
    ':','>','medspace':MuSpace(4);
    ';','thickspace':MuSpace(5);
    '!','negthinspace':MuSpace(-3);
    'negmedspace':MuSpace(-4);
    'negthickspace':MuSpace(-5);
    'enspace','enskip':begin Space.Width.Value:=0.5; Space.Width.Units:='em'; end;
    'newblock':begin
      Space.Width.Value:=0.11; Space.Stretch.Value:=0.33; Space.Shrink.Value:=0.07;
      Space.Width.Units:='em'; Space.Stretch.Units:='em'; Space.Shrink.Units:='em';
    end;
    'quad','qquad':begin Space.Width.Value:=1+Ord(Cmd='qquad'); Space.Width.Units:='em'; end;
    ' ','space':begin Space.Width.Value:=1/3; Space.Width.Units:='em'; end;
    'hfil','hfilneg','hss','hfill','hrulefill','dotfill':begin
      Space.Width.Units:=''; Space.Stretch.Value:=1; Space.Stretch.Order:=goFil;
      case Cmd of
        'hfilneg':Space.Stretch.Value:=-1;
        'hss':begin Space.Shrink.Value:=1; Space.Shrink.Order:=goFil; end;
        'hfill','hrulefill','dotfill':begin
          Space.Stretch.Order:=goFill;
          if Cmd<>'hfill' then Space.Leader:=1+Ord(Cmd='dotfill');
        end;
      end;
    end;
    'hspace','mspace':begin
      if (Cmd='hspace') and (Copy(Source,P,1)='*') then begin Inc(P); Space.Kind:=skProtected; end;
      Value:=ReadTeXGroup(Source,P,'{','}'); Q:=1;
      if (Cmd='hspace') and ReadFillArgument(Value,Fill) then begin
        Space.Width.Units:=''; Space.Stretch:=Fill; SkipTeXSpace(Source,P); Exit(P>Length(Source));
      end;
      if not ReadSpaceValue(Value,Q,Cmd='mspace',False,Space,Engine,Lengths) then Exit(False);
      SkipTeXSpace(Value,Q); if Q<=Length(Value) then Exit(False);
    end;
    else Exit(False);
  end;
  SkipTeXSpace(Source,P); Result:=P>Length(Source);
end;
function ReadMathSpace(const Source:string; out Width:Double; out Units:string):Boolean;
var Space:THorizontalSpace;
begin
  Result:=ReadHorizontalSpace(Source,Space) and (Space.Width.Units<>'');
  Width:=Space.Width.Value; Units:=Space.Width.Units;
end;
function ReadVerticalSkip(const Source,Command:string; var Position:Integer;
  var Space:THorizontalSpace; const Engine:string; Lengths:PLengthContext):Boolean;
var P,Q,Opening:Integer; Value:string;
  function ReadValue(const Text:string; var At:Integer):Boolean;
  var Next:Integer; RegisterName:string;
  begin
    Next:=At; SkipTeXSpace(Text,Next); RegisterName:=ReadTeXCommand(Text,Next);
    case RegisterName of
      'smallskipamount':Space.Stretch.Value:=1;
      'medskipamount':Space.Stretch.Value:=2;
      'bigskipamount':Space.Stretch.Value:=4;
      else Exit(ReadSpaceValue(Text,At,False,False,Space,Engine,Lengths));
    end;
    At:=Next; Space.Width.Value:=3*Space.Stretch.Value; Space.Shrink.Value:=Space.Stretch.Value;
    Space.Width.Units:='pt'; Space.Stretch.Units:='pt'; Space.Shrink.Units:='pt'; Result:=True;
  end;
begin
  case Command of
    'vfil','vfill','vfilneg','vss':Exit(ReadHorizontalSpace('\h'+Copy(Command,2,MaxInt),Space));
    'vspace','vskip','smallskip','medskip','bigskip':;
    else Exit(False);
  end;
  Space:=Default(THorizontalSpace); Space.Kind:=skGlue; P:=Position;
  case Command of
    'smallskip','medskip','bigskip':begin Q:=1; Exit(ReadValue('\'+Command+'amount',Q)); end;
    'vspace':begin
      SkipTeXSpace(Source,P);
      if Copy(Source,P,1)='*' then begin Space.Kind:=skProtected; Inc(P); SkipTeXSpace(Source,P); end;
      Opening:=P;
      if Copy(Source,P,1)='{' then begin
        Value:=ReadTeXGroup(Source,P,'{','}'); Q:=1;
        if (P<=Opening+1) or (Copy(Source,P-1,1)<>'}') or not ReadValue(Value,Q) then Exit(False);
        SkipTeXSpace(Value,Q); if Q<=Length(Value) then Exit(False);
      end else begin
        if not ReadValue(Source,P) or (Copy(Source,Opening,1)<>'\') then Exit(False);
      end;
    end;
    'vskip':if not ReadValue(Source,P) then Exit(False);
  end;
  Position:=P; Result:=True;
end;
function ReadVerticalSpace(const Source:string; out Width:Double; out Units:string):Boolean;
var P:Integer; Command:string; Space:THorizontalSpace;
begin
  P:=1; Command:=ReadTeXCommand(Source,P); Width:=0; Units:='';
  if not ReadVerticalSkip(Source,Command,P,Space) then Exit(False);
  SkipTeXSpace(Source,P); if P<=Length(Source) then Exit(False);
  Width:=Space.Width.Value; Units:=Space.Width.Units; Result:=True;
end;
function SpaceSource(Width:Double; const Units,Original:string):string;
var F:TFormatSettings; P,Q:Integer; Number,Command,PreviousUnit:string;
    Dimension:TSpaceDimension; PreviousWidth:Double; Vertical,Starred:Boolean;
begin
  F:=DefaultFormatSettings; F.DecimalSeparator:='.';
  Number:=FormatFloat('0.##########',Width,F)+Units; P:=1; Command:=ReadTeXCommand(Original,P);
  Vertical:=ReadVerticalSpace(Original,PreviousWidth,PreviousUnit); Starred:=False;
  if Vertical and (PreviousWidth=Width) and (PreviousUnit=Units) then Exit(Original);
  if (Command='hspace') or (Command='mspace') or (Command='vspace') then begin
    SkipTeXSpace(Original,P);
    Starred:=(Command<>'mspace') and (Copy(Original,P,1)='*');
    if Starred then begin Inc(P); SkipTeXSpace(Original,P); end;
    if Copy(Original,P,1)='{' then Inc(P);
  end else if (Command<>'kern') and (Command<>'mkern') and (Command<>'hskip') and
    (Command<>'mskip') and (Command<>'vskip') then P:=0;
  if P>0 then begin
    SkipTeXSpace(Original,P); Q:=P;
    if ReadSpaceDimension(Original,Q,Command[1]='m',Dimension) then begin
      if (Dimension.Value=Width) and (Dimension.Units=Units) then Exit(Original);
      Result:=Copy(Original,1,P-1);
      if EndsTeXControlWord(Result) then Result:=Result+' ';
      Exit(Result+Number+Copy(Original,Q,MaxInt));
    end;
  end;
  if Vertical then begin
    if Command='vskip' then Exit('\vskip '+Number);
    Result:='\vspace'; if Starred then Result:=Result+'*';
    Result:=Result+'{';
  end else if Units='mu' then Result:='\mspace{' else Result:='\hspace{';
  Result:=Result+Number+'}';
end;
end.
