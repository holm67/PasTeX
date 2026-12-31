unit TeXDimensions;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$modeswitch advancedrecords}
interface
const
  ScaledPointsPerPoint=65536;
  MaxTeXDimension=1073741823;
type
  TQuantityKind=(qInteger,qDimension,qGlue,qMathGlue);
  PQuantityKind=^TQuantityKind;
  TTeXQuantity=record
    Value,Stretch,Shrink:Integer;
    StretchOrder,ShrinkOrder:Byte;
    Kind:TQuantityKind;
  end;
  TMathSkips=array[3..5] of TTeXQuantity;
  TQuantityLookup=function(const Name,Source:string; var Position:Integer; out Amount:TTeXQuantity):Boolean of object;
  TLengthMetric=(lmEm,lmEx,lmLineWidth,lmHSize,lmColumnWidth,lmTextWidth,lmTextHeight,lmPaperWidth,lmPaperHeight,
    lmWidth,lmHeight,lmDepth,lmMarginWidth,lmMarginSep,lmMarginPush,lmColumnSep,lmMathSurround,
    lmMaxDepth,lmTopSkip,lmBaseline,lmLineSkip,lmLineSkipLimit,lmParSkip,lmEmergencyStretch,lmParIndent,lmLeftSkip,lmRightSkip,lmParFillSkip,
    lmAboveDisplay,lmBelowDisplay,lmAboveShort,lmBelowShort,lmSpaceSkip,lmXSpaceSkip,lmScriptSpace,lmNullDelimiter,
    lmFrameSep,lmFrameRule,lmTabColSep,lmArrayColSep,lmArrayRuleWidth,lmDoubleRuleSep,lmExtraRowHeight,lmJot,
    lmMathIndent,lmMultlineGap,lmMultlineTagGap,lmUnitLength,
    lmHeavyRuleWidth,lmLightRuleWidth,lmMidRuleWidth,lmAboveRuleSep,lmBelowRuleSep);
  TBoxMetric=lmFrameSep..lmBelowRuleSep;
  TDisplayMetric=lmAboveDisplay..lmBelowShort;
  PLengthContext=^TLengthContext;
  TLengthContext=record
    Known,Modified:set of TLengthMetric;
    Values:array[TLengthMetric] of Integer;
    MathSkips:TMathSkips;
    BaseSize:Byte;
    Lookup:TQuantityLookup;
    Engine:string;
    procedure Put(Metric:TLengthMetric; Points:Double);
    procedure SetWidth(Points:Double);
    function MetricValue(Metric:TLengthMetric; out Amount:TTeXQuantity):Boolean;
    function Resolve(const Name,Source:string; var P:Integer; out Amount:TTeXQuantity):Boolean;
  end;
  TLengthOptions=set of (loBarePoints,loExpression,loInternal,loProjection,loClamp);
const DisplaySkipNames:array[TDisplayMetric] of string=
  ('abovedisplayskip','belowdisplayskip','abovedisplayshortskip','belowdisplayshortskip');
function AddQuantity(var Value:TTeXQuantity; const Term:TTeXQuantity; Sign:Integer):Boolean;
function ScaleQuantity(var Value:TTeXQuantity; Factor,Divisor:Integer; Truncate:Boolean=False):Boolean;
function FontLengths(Em:Double; LineWidth:Double=0):TLengthContext;
function BoxMetric(const Name:string; out Metric:TLengthMetric):Boolean;
function LayoutMetric(const Name:string; out Metric:TLengthMetric):Boolean;
function MetricKind(Metric:TLengthMetric):TQuantityKind;
function ClassDisplaySkip(Base:Integer; const SizeName:string; Metric:TDisplayMetric):TTeXQuantity;
function MathSkipIndex(const Name:string):Integer;
function MathSkip(Lengths:PLengthContext; Index:Integer):TTeXQuantity;
function ReadTeXQuantity(const Source:string; var Position:Integer; const Context:TLengthContext;
  Kind:TQuantityKind; out Amount:TTeXQuantity; Options:TLengthOptions=[]):Boolean;
function TryTeXLength(const Source:string; const Context:TLengthContext; out Points:Double;
  Options:TLengthOptions=[]):Boolean;
function TeXLength(const Source:string; const Context:TLengthContext; Fallback:Double;
  Options:TLengthOptions=[]):Double;
function ScaleInteger(Value,Factor,Divisor,Limit:Integer; out Scaled:Integer):Boolean;
function TeXQuantityText(const Amount:TTeXQuantity):string;
procedure UnitRatio(const Units:string; out Numerator,Denominator:Integer);
function UnitPoints(const Units:string):Double;
function TeXDecimal(const S:string; Fallback:Double):Double;
function ReadTeXSign(const Source:string; var P:Integer):Integer;
function ReadTeXFactor(const Source:string; var Position:Integer; out Whole,Fraction:Integer; Decimal:Boolean):Boolean;
implementation
uses Math,SysUtils,TeXMacros;
const Limits:array[TQuantityKind] of Integer=(High(Integer),MaxTeXDimension,MaxTeXDimension,MaxTeXDimension);

function TeXDecimal(const S:string; Fallback:Double):Double;
var I,Code:Integer;
begin
  { TeX font scales and point sizes are ordinary decimal values. }
  if (S='') or (Length(S)>64) then Exit(Fallback);
  for I:=1 to Length(S) do
    if not (S[I] in ['0'..'9','+','-','.',#9,#10,#13,' ']) then Exit(Fallback);
  Val(Trim(S),Result,Code);
  if (Code<>0) or (Abs(Result)>=16384) then Result:=Fallback;
end;

procedure UnitRatio(const Units:string; out Numerator,Denominator:Integer);
begin
  Denominator:=1;
  case Units of
    'pt':Numerator:=1;
    'pc':Numerator:=12;
    'bp':begin Numerator:=7227; Denominator:=7200; end;
    'in':begin Numerator:=7227; Denominator:=100; end;
    'cm':begin Numerator:=7227; Denominator:=254; end;
    'mm':begin Numerator:=7227; Denominator:=2540; end;
    'dd':begin Numerator:=1238; Denominator:=1157; end;
    'cc':begin Numerator:=14856; Denominator:=1157; end;
    'sp':begin Numerator:=1; Denominator:=ScaledPointsPerPoint; end;
    else Numerator:=0;
  end;
end;

function UnitPoints(const Units:string):Double;
var N,D:Integer;
begin UnitRatio(Units,N,D); Result:=N/D; end;

procedure TLengthContext.Put(Metric:TLengthMetric; Points:Double);
begin
  if IsNan(Points) or (Abs(Points)>=16384) then begin Exclude(Known,Metric); Exit; end;
  Include(Known,Metric); Values[Metric]:=Round(Points*ScaledPointsPerPoint);
end;

procedure TLengthContext.SetWidth(Points:Double);
begin
  Put(lmLineWidth,Points); Put(lmColumnWidth,Points); Put(lmTextWidth,Points);
end;

function MathSkipIndex(const Name:string):Integer;
begin
  case Name of
    'thinmuskip':Result:=3;
    'medmuskip':Result:=4;
    'thickmuskip':Result:=5;
    else Result:=0;
  end;
end;

function MathSkip(Lengths:PLengthContext; Index:Integer):TTeXQuantity;
begin
  if (Lengths<>nil) and (Lengths^.MathSkips[Index].Kind=qMathGlue) then Exit(Lengths^.MathSkips[Index]);
  Result:=Default(TTeXQuantity); Result.Kind:=qMathGlue; Result.Value:=Index*ScaledPointsPerPoint;
  case Index of
    4:begin Result.Stretch:=2*ScaledPointsPerPoint; Result.Shrink:=4*ScaledPointsPerPoint; end;
    5:Result.Stretch:=5*ScaledPointsPerPoint;
  end;
end;

function FontLengths(Em,LineWidth:Double):TLengthContext;
begin
  Result:=Default(TLengthContext);
  Result.BaseSize:=10;
  if Em>0 then begin Result.Put(lmEm,Em); Result.Put(lmEx,Em*0.430556); end;
  if LineWidth>0 then Result.SetWidth(LineWidth);
  Result.Put(lmFrameSep,3); Result.Put(lmFrameRule,0.4); Result.Put(lmTabColSep,6);
  Result.Put(lmArrayColSep,5); Result.Put(lmArrayRuleWidth,0.4); Result.Put(lmColumnSep,10);
  Result.Put(lmDoubleRuleSep,2); Result.Put(lmExtraRowHeight,0);
  Result.Put(lmJot,3); Result.Put(lmUnitLength,1);
  Result.Put(lmMathIndent,2.5*Em); Result.Put(lmMultlineGap,10); Result.Put(lmMultlineTagGap,10);
  Result.Put(lmHeavyRuleWidth,0.08*Em); Result.Put(lmLightRuleWidth,0.05*Em);
  Result.Put(lmMidRuleWidth,0.03*Em); Result.Put(lmAboveRuleSep,0.4*0.430556*Em);
  Result.Put(lmBelowRuleSep,0.65*0.430556*Em);
  Result.Put(lmMathSurround,0); Result.Put(lmLineSkip,1);
  Result.Put(lmScriptSpace,0.5); Result.Put(lmNullDelimiter,1.2);
  Result.Known:=Result.Known+[lmLineSkipLimit,lmEmergencyStretch,lmLeftSkip..lmXSpaceSkip];
end;

function LayoutMetric(const Name:string; out Metric:TLengthMetric):Boolean;
var Display:TDisplayMetric;
begin
  case Name of
    'maxdepth':Metric:=lmMaxDepth;
    'topskip':Metric:=lmTopSkip;
    'baselineskip':Metric:=lmBaseline;
    'lineskip':Metric:=lmLineSkip;
    'lineskiplimit':Metric:=lmLineSkipLimit;
    'parskip':Metric:=lmParSkip;
    'emergencystretch':Metric:=lmEmergencyStretch;
    'parindent':Metric:=lmParIndent;
    'leftskip':Metric:=lmLeftSkip;
    'rightskip':Metric:=lmRightSkip;
    'parfillskip':Metric:=lmParFillSkip;
    'spaceskip':Metric:=lmSpaceSkip;
    'xspaceskip':Metric:=lmXSpaceSkip;
    'scriptspace':Metric:=lmScriptSpace;
    'nulldelimiterspace':Metric:=lmNullDelimiter;
    else begin
      if Length(Name)>=16 then for Display:=lmAboveDisplay to lmBelowShort do
        if DisplaySkipNames[Display]=Name then begin Metric:=Display; Exit(True); end;
      Exit(False);
    end;
  end;
  Result:=True;
end;

function MetricKind(Metric:TLengthMetric):TQuantityKind;
begin
  if Metric in [lmTopSkip..lmLineSkip,lmParSkip,lmLeftSkip..lmXSpaceSkip] then Result:=qGlue
  else Result:=qDimension;
end;

function ClassDisplaySkip(Base:Integer; const SizeName:string; Metric:TDisplayMetric):TTeXQuantity;
{ Standard LaTeX size files. Each row gives the normal skip, the stretch
  above a short line and the skip below it, in half points. }
const Spacing:array[0..5,0..6] of Byte=(
  (12,4,8,2,6,2,4), (17,6,8,4,8,4,4), (16,4,8,2,8,4,4),
  (20,4,10,6,12,6,6), (22,6,12,6,13,7,6), (24,6,14,6,13,7,6));
var Row,Column:Integer;
begin
  Base:=EnsureRange(Base,10,12); Row:=Base-7;
  if SizeName='small' then begin if Base=10 then Row:=1 else Dec(Row); end
  else if SizeName='footnotesize' then case Base of 10:Row:=0; 11:Row:=2; 12:Row:=3; end;
  Result:=Default(TTeXQuantity); Result.Kind:=qGlue;
  if Metric=lmAboveShort then Result.Stretch:=Spacing[Row,3]*(ScaledPointsPerPoint div 2)
  else begin
    if Metric=lmBelowShort then Column:=4 else Column:=0;
    Result.Value:=Spacing[Row,Column]*(ScaledPointsPerPoint div 2);
    Result.Stretch:=Spacing[Row,Column+1]*(ScaledPointsPerPoint div 2);
    Result.Shrink:=Spacing[Row,Column+2]*(ScaledPointsPerPoint div 2);
  end;
end;

function BoxMetric(const Name:string; out Metric:TLengthMetric):Boolean;
begin
  case Name of
    'fboxsep':Metric:=lmFrameSep;
    'fboxrule':Metric:=lmFrameRule;
    'tabcolsep':Metric:=lmTabColSep;
    'arraycolsep':Metric:=lmArrayColSep;
    'jot':Metric:=lmJot;
    'mathindent':Metric:=lmMathIndent;
    'multlinegap':Metric:=lmMultlineGap;
    'multlinetaggap':Metric:=lmMultlineTagGap;
    'unitlength':Metric:=lmUnitLength;
    'arrayrulewidth':Metric:=lmArrayRuleWidth;
    'doublerulesep':Metric:=lmDoubleRuleSep;
    'extrarowheight':Metric:=lmExtraRowHeight;
    'heavyrulewidth':Metric:=lmHeavyRuleWidth;
    'lightrulewidth':Metric:=lmLightRuleWidth;
    'cmidrulewidth':Metric:=lmMidRuleWidth;
    'aboverulesep':Metric:=lmAboveRuleSep;
    'belowrulesep':Metric:=lmBelowRuleSep;
    else Exit(False);
  end;
  Result:=True;
end;

function TLengthContext.Resolve(const Name,Source:string; var P:Integer; out Amount:TTeXQuantity):Boolean;
var Metric:TLengthMetric; Skip:Integer;
begin
  Amount:=Default(TTeXQuantity); Amount.Kind:=qDimension;
  if Assigned(Lookup) then begin
    if Lookup(Name,Source,P,Amount) then begin
      if (Amount.Kind in [qDimension,qGlue]) and LayoutMetric(Name,Metric) and
         (Metric<=lmParIndent) and (Metric in Known) then Amount.Value:=Values[Metric];
      Exit(True);
    end;
    Amount:=Default(TTeXQuantity); Amount.Kind:=qDimension;
  end;
  case Name of
    'z@':Exit(True);
    'p@':begin Amount.Value:=ScaledPointsPerPoint; Exit(True); end;
    'maxdimen':begin Amount.Value:=MaxTeXDimension; Exit(True); end;
    'linewidth':Metric:=lmLineWidth;
    'hsize':if lmHSize in Known then Metric:=lmHSize else Metric:=lmLineWidth;
    'textwidth':Metric:=lmTextWidth;
    'columnwidth':Metric:=lmColumnWidth;
    'textheight','vsize':Metric:=lmTextHeight;
    'paperheight':Metric:=lmPaperHeight;
    'paperwidth':Metric:=lmPaperWidth;
    'width':Metric:=lmWidth;
    'height':Metric:=lmHeight;
    'depth':Metric:=lmDepth;
    'totalheight':begin
      if not ([lmHeight,lmDepth]<=Known) then Exit(False);
      Amount.Value:=Values[lmHeight]+Values[lmDepth]; Exit(Abs(Amount.Value)<=MaxTeXDimension);
    end;
    'columnsep':Metric:=lmColumnSep;
    'marginparwidth':Metric:=lmMarginWidth;
    'marginparsep':Metric:=lmMarginSep;
    'marginparpush':Metric:=lmMarginPush;
    'mathsurround':Metric:=lmMathSurround;
    'ccwd':Metric:=lmEm;
    else if not BoxMetric(Name,Metric) and not LayoutMetric(Name,Metric) then begin
      Skip:=MathSkipIndex(Name);
      if Skip=0 then Exit(False);
      Amount:=MathSkip(@Self,Skip); Exit(True);
    end;
  end;
  Result:=MetricValue(Metric,Amount);
end;

function TLengthContext.MetricValue(Metric:TLengthMetric; out Amount:TTeXQuantity):Boolean;
begin
  Result:=Metric in Known; if not Result then Exit;
  Amount:=Default(TTeXQuantity); Amount.Kind:=MetricKind(Metric); Amount.Value:=Values[Metric];
  if not (Metric in Modified) then case Metric of
    lmParSkip:Amount.Stretch:=ScaledPointsPerPoint;
    lmParFillSkip:begin Amount.Stretch:=ScaledPointsPerPoint; Amount.StretchOrder:=2; end;
    lmAboveDisplay..lmBelowShort:Amount:=ClassDisplaySkip(BaseSize,'',Metric);
  end;
end;

function ReadTeXSign(const Source:string; var P:Integer):Integer;
begin
  SkipTeXSpace(Source,P); Result:=1;
  while (P<=Length(Source)) and (Source[P] in ['+','-']) do begin
    if Source[P]='-' then Result:=-Result;
    Inc(P); SkipTeXSpace(Source,P);
  end;
end;

function ReadTeXFactor(const Source:string; var Position:Integer; out Whole,Fraction:Integer; Decimal:Boolean):Boolean;
var P,Start,I,Base,Digit:Integer;
begin
  P:=Position; Whole:=0; Fraction:=0; Base:=10;
  if (P<1) or (P>Length(Source)) then Exit(False);
  case Source[P] of
    '''':begin Base:=8; Inc(P); end;
    '"':begin Base:=16; Inc(P); end;
  end;
  Start:=P;
  while P<=Length(Source) do begin
    case Source[P] of
      '0'..'9':Digit:=Ord(Source[P])-Ord('0');
      'A'..'F':Digit:=Ord(Source[P])-Ord('A')+10;
      else Break;
    end;
    if Digit>=Base then Break;
    if Whole>(High(Integer)-Digit) div Base then Exit(False);
    Whole:=Whole*Base+Digit; Inc(P);
  end;
  if Decimal and (Base=10) and (P<=Length(Source)) and (Source[P] in ['.',',']) then begin
    Inc(P); Start:=P;
    while (P<=Length(Source)) and (Source[P] in ['0'..'9']) do Inc(P);
    { TeX's round_decimals works backwards over at most 17 digits. }
    for I:=Min(P-1,Start+16) downto Start do
      Fraction:=(Fraction+(Ord(Source[I])-Ord('0'))*131072) div 10;
    Fraction:=(Fraction+1) div 2;
  end else if P=Start then Exit(False);
  Position:=P; Result:=True;
end;

function ScaleInteger(Value,Factor,Divisor,Limit:Integer; out Scaled:Integer):Boolean;
var Wide,Denom:Int64; Negative:Boolean;
begin
  if Divisor=0 then Exit(False);
  Wide:=Int64(Value)*Factor; Negative:=(Wide<0) xor (Divisor<0);
  Denom:=Abs(Int64(Divisor)); Wide:=(Abs(Wide)+Denom div 2) div Denom;
  Result:=Wide<=Limit;
  if Result then begin Scaled:=Integer(Wide); if Negative then Scaled:=-Scaled; end;
end;

function AddQuantity(var Value:TTeXQuantity; const Term:TTeXQuantity; Sign:Integer):Boolean;
  function Add(var A:Integer; B:Integer):Boolean;
  var Wide:Int64;
  begin
    Wide:=Int64(A)+Sign*B; Result:=Abs(Wide)<=Limits[Value.Kind];
    if Result then A:=Integer(Wide);
  end;
  function AddGlue(var A:Integer; var Order:Byte; B:Integer; Other:Byte):Boolean;
  begin
    Result:=True;
    { e-TeX copies a higher-order component verbatim, even during subtraction. }
    if Order=Other then Result:=Add(A,B)
    else if (Other>Order) and (B<>0) then begin A:=B; Order:=Other; end;
    if A=0 then Order:=0;
  end;
begin
  Result:=Add(Value.Value,Term.Value) and ((Value.Kind<qGlue) or
    (AddGlue(Value.Stretch,Value.StretchOrder,Term.Stretch,Term.StretchOrder) and
     AddGlue(Value.Shrink,Value.ShrinkOrder,Term.Shrink,Term.ShrinkOrder)));
end;

function ScaleQuantity(var Value:TTeXQuantity; Factor,Divisor:Integer; Truncate:Boolean):Boolean;
  function Scale(var N:Integer):Boolean;
  begin
    if Truncate and (Divisor<>0) and (Factor=1) then begin N:=N div Divisor; Exit(True); end;
    Result:=ScaleInteger(N,Factor,Divisor,Limits[Value.Kind],N);
  end;
begin
  Result:=Scale(Value.Value) and ((Value.Kind<qGlue) or (Scale(Value.Stretch) and Scale(Value.Shrink)));
end;

function ReadTeXQuantity(const Source:string; var Position:Integer; const Context:TLengthContext;
  Kind:TQuantityKind; out Amount:TTeXQuantity; Options:TLengthOptions):Boolean;
var P:Integer;
  function Keyword(const Word:string):Boolean;
  var Q:Integer;
  begin
    Q:=P; SkipTeXSpace(Source,Q);
    Result:=SameText(Copy(Source,Q,Length(Word)),Word);
    if Result then P:=Q+Length(Word);
  end;
  function Expression(Expected:TQuantityKind; Depth:Integer; out Value:TTeXQuantity):Boolean; forward;
  function Internal(Depth:Integer; Hint:TQuantityKind; out Value:TTeXQuantity):Boolean;
  var Name:string; Expected:TQuantityKind; Q,Slot,Fraction:Integer; Closed:Boolean;
  begin
    Name:=ReadTeXCommand(Source,P);
    case Name of
      'numexpr':Expected:=qInteger;
      'dimexpr':Expected:=qDimension;
      'glueexpr':Expected:=qGlue;
      'muexpr':Expected:=qMathGlue;
      else begin
        if Context.Resolve(Name,Source,P,Value) then Exit(True);
        { Declaration projection needs the token boundary before named
          registers are bound. Only a later registry scan evaluates them. }
        if not (loProjection in Options) or (Name='') or (Name='relax') or
           (Name='else') or (Name='fi') or (Name='end') then Exit(False);
        if (Name='count') or (Name='dimen') or (Name='skip') or (Name='muskip') then begin
          SkipTeXSpace(Source,P);
          if not ReadTeXFactor(Source,P,Slot,Fraction,False) then Exit(False);
          if Name='count' then Hint:=qInteger;
        end else if Name='value' then begin
          ReadTeXGroup(Source,P,'{','}',False,@Closed);
          if not Closed then Exit(False);
          Hint:=qInteger;
        end;
        Value.Kind:=Hint; Value.Value:=1; Exit(True);
      end;
    end;
    Result:=Expression(Expected,Depth+1,Value);
    if Result then begin
      Q:=P; SkipTeXSpace(Source,Q);
      if ReadTeXCommand(Source,Q)='relax' then P:=Q;
    end;
  end;
  function Dimension(Expected:TQuantityKind; Depth:Integer; Infinite:Boolean;
    out Value:TTeXQuantity; out Order:Byte):Boolean;
  var Whole,Fraction,Sign,N,D,UnitSize:Integer; UnitName:string; Metric:TLengthMetric;
      Measure:TTeXQuantity; Wide:Int64; MathUnits:Boolean;
  begin
    Result:=False; Order:=0; Sign:=ReadTeXSign(Source,P);
    if (P>Length(Source)) or (Depth>32) then Exit;
    MathUnits:=Expected=qMathGlue;
    if (loProjection in Options) and (P<Length(Source)) and (Source[P]='#') and
       (Source[P+1] in ['1'..'9']) then begin
      Inc(P,2); Value:=Default(TTeXQuantity); Value.Kind:=Expected; Value.Value:=1;
      if Expected=qDimension then begin
        UnitRatio(LowerCase(Copy(Source,P,2)),N,D);
        if N<>0 then Inc(P,2);
      end;
      Exit(True);
    end;
    if Source[P]='\' then begin
      if not Internal(Depth,Expected,Value) then Exit;
      if (Value.Kind<>qInteger) or (Expected=qInteger) then begin
        if ((Value.Kind=qMathGlue)<>MathUnits) and (Expected<>qInteger) then Exit;
        Value.Value:=Sign*Value.Value;
        if (Expected in [qGlue,qMathGlue]) and (Value.Kind in [qGlue,qMathGlue]) and not Infinite then begin
          Value.Stretch:=Sign*Value.Stretch; Value.Shrink:=Sign*Value.Shrink;
        end else begin Value.Stretch:=0; Value.Shrink:=0; Value.StretchOrder:=0; Value.ShrinkOrder:=0; end;
        Value.Kind:=Expected; Exit(True);
      end;
      Whole:=Value.Value; Fraction:=0;
    end else if not ReadTeXFactor(Source,P,Whole,Fraction,Expected<>qInteger) then Exit;
    Value:=Default(TTeXQuantity); Value.Kind:=Expected;
    if Expected=qInteger then begin Value.Value:=Sign*Whole; Exit(True); end;
    SkipTeXSpace(Source,P);
    if Infinite then begin
      if Keyword('fil') then Order:=2
      else if ((Context.Engine='') or (Context.Engine='lualatex')) and Keyword('fi') then Order:=1;
      if Order>0 then while (Order<4) and Keyword('l') do Inc(Order);
    end;
    Wide:=0; if Order>0 then Wide:=Int64(Whole)*ScaledPointsPerPoint+Fraction
    else if MathUnits then begin
      if not Keyword('mu') then Exit;
      Wide:=Int64(Whole)*ScaledPointsPerPoint+Fraction;
    end else begin
      if (P<=Length(Source)) and (Source[P]='\') then begin
        if not Internal(Depth,qDimension,Measure) or (Measure.Kind in [qInteger,qMathGlue]) then Exit;
        UnitSize:=Measure.Value;
      end else if Keyword('em') or Keyword('ex') then begin
        if Source[P-1] in ['m','M'] then Metric:=lmEm else Metric:=lmEx;
        if not (Metric in Context.Known) then Exit;
        UnitSize:=Context.Values[Metric];
      end else begin
        if Keyword('true') then SkipTeXSpace(Source,P);
        UnitName:=LowerCase(Copy(Source,P,2)); UnitRatio(UnitName,N,D);
        if N=0 then begin
          if not (loBarePoints in Options) then Exit;
          N:=1; D:=1;
        end else Inc(P,2);
        if UnitName='sp' then Wide:=Whole
        else Wide:=(Int64(Whole)*ScaledPointsPerPoint+Fraction)*N div D;
        UnitSize:=0;
      end;
      if UnitSize<>0 then Wide:=Int64(Whole)*UnitSize+Int64(Fraction)*UnitSize div ScaledPointsPerPoint;
    end;
    { TeX's scan_dimen recovers an oversized literal with max_dimen.
      Strict callers still reject invalid assignments and expressions. }
    if Abs(Wide)>MaxTeXDimension then begin
      if not (loClamp in Options) then Exit;
      Wide:=MaxTeXDimension;
    end;
    Value.Value:=Sign*Integer(Wide); Result:=True;
  end;
  function Factor(Expected:TQuantityKind; Depth:Integer; out Value:TTeXQuantity):Boolean;
  var Order:Byte; Extra:TTeXQuantity;
  begin
    SkipTeXSpace(Source,P);
    if (P>Length(Source)) or (Depth>32) then Exit(False);
    if (Source[P]='(') and (Depth>0) then begin
      Inc(P); if not Expression(Expected,Depth+1,Value) then Exit(False);
      SkipTeXSpace(Source,P); Result:=(P<=Length(Source)) and (Source[P]=')');
      if Result then Inc(P); Exit;
    end;
    if not Dimension(Expected,Depth,False,Value,Order) then Exit(False);
    if Expected in [qGlue,qMathGlue] then begin
      if Keyword('plus') then begin
        if not Dimension(Expected,Depth,True,Extra,Value.StretchOrder) then Exit(False);
        Value.Stretch:=Extra.Value;
      end;
      if Keyword('minus') then begin
        if not Dimension(Expected,Depth,True,Extra,Value.ShrinkOrder) then Exit(False);
        Value.Shrink:=Extra.Value;
      end;
    end;
    Result:=True;
  end;
  function Expression(Expected:TQuantityKind; Depth:Integer; out Value:TTeXQuantity):Boolean;
  var Term,Operand:TTeXQuantity; Multiplier,Divisor,Sign:Integer; Op:Char;
    function OperatorToken:Char;
    var Q:Integer;
    begin
      Q:=P; SkipTeXSpace(Source,Q);
      if (Q>Length(Source)) or not (Source[Q] in ['+','-','*','/']) then Exit(#0);
      Result:=Source[Q]; P:=Q+1;
    end;
  begin
    if Depth>32 then Exit(False);
    Sign:=0;
    repeat
      if not Factor(Expected,Depth,Term) then Exit(False);
      Op:=OperatorToken;
      if (Expected>=qGlue) and (Op<>#0) then begin
        if Term.Stretch=0 then Term.StretchOrder:=0;
        if Term.Shrink=0 then Term.ShrinkOrder:=0;
      end;
      while Op in ['*','/'] do begin
        Multiplier:=1;
        if Op='*' then begin
          if not Factor(qInteger,Depth,Operand) then Exit(False);
          Multiplier:=Operand.Value; Op:=OperatorToken;
        end;
        Divisor:=1;
        if Op='/' then begin
          if not Factor(qInteger,Depth,Operand) then Exit(False);
          Divisor:=Operand.Value; Op:=OperatorToken;
        end;
        if not ScaleQuantity(Term,Multiplier,Divisor) then Exit(False);
      end;
      if Sign=0 then Value:=Term else if not AddQuantity(Value,Term,Sign) then Exit(False);
      if Op='-' then Sign:=-1 else Sign:=1;
    until Op=#0;
    Result:=True;
  end;
begin
  P:=Position; if P<1 then Exit(False);
  if loInternal in Options then begin
    SkipTeXSpace(Source,P); Result:=(P<=Length(Source)) and (Source[P]='\') and Internal(0,Kind,Amount);
  end else if loExpression in Options then Result:=Expression(Kind,1,Amount)
  else Result:=Factor(Kind,0,Amount);
  if Result then Position:=P;
end;

function TryTeXLength(const Source:string; const Context:TLengthContext; out Points:Double;
  Options:TLengthOptions):Boolean;
var P:Integer; Value:TTeXQuantity;
begin
  P:=1; if not ReadTeXQuantity(Source,P,Context,qDimension,Value,Options) then Exit(False);
  SkipTeXSpace(Source,P); Result:=P>Length(Source);
  if Result then Points:=Value.Value/ScaledPointsPerPoint;
end;

function TeXLength(const Source:string; const Context:TLengthContext; Fallback:Double; Options:TLengthOptions):Double;
begin if not TryTeXLength(Source,Context,Result,Options) then Result:=Fallback; end;

function TeXQuantityText(const Amount:TTeXQuantity):string;
const Orders:array[1..4] of string=('fi','fil','fill','filll');
  function FormatValue(Value:Integer; Order:Byte):string;
  var S,Delta:Integer;
  begin
    Result:=''; if Value<0 then begin Result:='-'; Value:=-Value; end;
    Result:=Result+IntToStr(Value div ScaledPointsPerPoint)+'.';
    S:=10*(Value mod ScaledPointsPerPoint)+5; Delta:=10;
    repeat
      if Delta>ScaledPointsPerPoint then Inc(S,32768-50000);
      Result:=Result+Chr(Ord('0')+S div ScaledPointsPerPoint);
      S:=10*(S mod ScaledPointsPerPoint); Delta:=Delta*10;
    until S<=Delta;
    if Order>0 then Result:=Result+Orders[Order]
    else if Amount.Kind=qMathGlue then Result:=Result+'mu' else Result:=Result+'pt';
  end;
begin
  if Amount.Kind=qInteger then Exit(IntToStr(Amount.Value));
  Result:=FormatValue(Amount.Value,0);
  if Amount.Stretch<>0 then Result:=Result+' plus '+FormatValue(Amount.Stretch,Amount.StretchOrder);
  if Amount.Shrink<>0 then Result:=Result+' minus '+FormatValue(Amount.Shrink,Amount.ShrinkOrder);
end;
end.
