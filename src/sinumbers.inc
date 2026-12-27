{ SPDX-License-Identifier: GPL-3.0-or-later }
{ Keep significant zeroes and round in decimal, independently of the system
  locale and the binary floating point range. }
function FirstNonZero(const S:string):Integer;
begin
  Result:=1;
  while (Result<=Length(S)) and (S[Result]='0') do Inc(Result);
end;
function TrimZeroes(const S:string):string;
begin Result:=Copy(S,Min(FirstNonZero(S),Length(S)),MaxInt); end;

procedure NormalizeMantissa(var Whole,Fraction:string; var Exponent:Integer; Settings:TPackageSettings; Exact:Boolean);
var Digits,Mode,Direction:string; Shift,Point,First,Precision,Keep,N:Integer; Up,Figures:Boolean;
  procedure ShiftPoint;
  begin
    if (Mode='scientific') or (Mode='engineering') then begin
      Shift:=Point-1;
      if Mode='engineering' then Shift:=Shift-((Shift+Exponent) mod 3+3) mod 3;
      Inc(Exponent,Shift); Dec(Point,Shift);
    end;
  end;
begin
  Digits:=Whole+Fraction; First:=FirstNonZero(Digits);
  Point:=Length(Whole)-First+1; Delete(Digits,1,First-1);
  Mode:=Settings.Values['exponent-mode'];
  if Digits<>'' then ShiftPoint;
  Figures:=Settings.Values['round-mode']='figures';
  if Figures and (Digits='') then Exit;
  if Exact and (Figures or (Settings.Values['round-mode']='places')) then begin
    Precision:=EnsureRange(StrToIntDef(Settings.Values['round-precision'],2),-256,256);
    if Figures then Keep:=Precision else Keep:=Point+Precision;
    if Keep<Length(Digits) then begin
      Direction:=Settings.Values['round-direction'];
      Up:=(Direction='up') and (FirstNonZero(Copy(Digits,Max(Keep+1,1),MaxInt))<=Length(Digits)-Max(0,Keep));
      if (Keep>=0) and (Direction<>'down') and (Direction<>'up') then begin
        Up:=Digits[Keep+1]>='5';
        if (Digits[Keep+1]='5') and (Settings.Values['round-half']='even') and
           (FirstNonZero(Copy(Digits,Keep+2,MaxInt))>=Length(Digits)-Keep) then
          Up:=(Keep>0) and Odd(Ord(Digits[Keep]));
      end;
      SetLength(Digits,Max(Keep,0));
      if Up then begin
        N:=Length(Digits);
        while (N>0) and (Digits[N]='9') do begin Digits[N]:='0'; Dec(N); end;
        if N>0 then Inc(Digits[N])
        else begin
          Digits:='1'+Digits; Inc(Point,1-Min(Keep,0));
          if Figures and (Keep>0) and not ((Mode='engineering') and (Point>3)) then SetLength(Digits,Keep);
          ShiftPoint;
        end;
      end;
    end else if (Keep>Length(Digits)) and (Digits<>'') and (Settings.Values['round-pad']<>'false') then
      Digits:=Digits+StringOfChar('0',Keep-Length(Digits));
    if Digits='' then begin
      Whole:='0'; Fraction:='';
      if not Figures and (Precision>0) and (Settings.Values['round-pad']<>'false') then
        Fraction:=StringOfChar('0',Precision);
      Exit;
    end;
  end;
  if Digits='' then Exit;
  if Point<=0 then begin Whole:='0'; Fraction:=StringOfChar('0',-Point)+Digits; end
  else begin
    Whole:=Copy(Digits,1,Point);
    if Point>Length(Digits) then Whole:=Whole+StringOfChar('0',Point-Length(Digits));
    Fraction:=Copy(Digits,Point+1,MaxInt);
  end;
end;

function NumberTokens(const Value:string; Settings:TPackageSettings; var Tokens:TTokenMap):string;
var S,Sign,Comparison,Whole,Fraction,Uncertainty,Decimal,Separator,Group,ExpSign,Power,Other,Body:string;
    SignStart,First,DecimalAt,Last,ExpAt,Exponent,Minimum,Initial,Step,P,I,N:Integer;
    SourceIndex:array of Integer; Zero,HaveDecimal,Separate:Boolean;
  function At(C:Char):Boolean;
  begin Result:=(P<=Length(S)) and (S[P]=C); end;
  function Digits:string;
  var A:Integer;
  begin
    A:=P; while (P<=Length(S)) and (S[P] in ['0'..'9']) do Inc(P);
    Result:=Copy(S,A,P-A);
  end;
  function Token(const Text:string; A,B:Integer):string;
  begin
    if (Tokens.Parts=nil) or (B<=A) then Exit(Text);
    Result:=Tokens.Add(Text,Value,SourceIndex[A-1],SourceIndex[B-1]);
  end;
  function Grouped(const Text:string; RightSide:Boolean; Start,After:Integer):string;
  var J,K,L:Integer; Split:Boolean; Buffer:TAnsiStringBuilder;
  begin
    L:=Length(Text);
    if (L<Minimum) or (L<=Initial) or (Group='none') or (Group='false') or
       (RightSide and (Group='integer')) or (not RightSide and (Group='decimal')) then Exit(Token(Text,Start,After));
    Buffer:=TAnsiStringBuilder.Create(L); J:=1;
    try
      for K:=1 to L do begin
        if RightSide then Split:=(K>=Initial) and ((K-Initial) mod Step=0)
        else Split:=(L-K>=Initial) and ((L-K-Initial) mod Step=0);
        if Split or (K=L) then begin
          Buffer.Append(Token(Copy(Text,J,K-J+1),Start+(J-1)*(After-Start) div L,Start+K*(After-Start) div L));
          if K<L then Buffer.Append(Separator);
          J:=K+1;
        end;
      end;
      Result:=Buffer.ToString;
    finally Buffer.Free; end;
  end;
begin
  Result:=Value;
  if (Value='') or (Settings.Values['parse-numbers']='false') or (Length(Value)>16384) then Exit;
  SetLength(S,Length(Value)); N:=0;
  if Tokens.Parts<>nil then SetLength(SourceIndex,Length(Value)+1);
  for I:=1 to Length(Value) do if not (Value[I] in [' ',#9,#10,#13]) then begin
    if Tokens.Parts<>nil then SourceIndex[N]:=I;
    Inc(N); S[N]:=Value[I];
  end;
  if Tokens.Parts<>nil then SourceIndex[N]:=Length(Value)+1;
  SetLength(S,N); if N=0 then Exit;
  P:=1; Comparison:=''; Sign:='';
  if At('\') and (Copy(S,P,3)<>'\pm') and (Copy(S,P,3)<>'\mp') then begin
    Comparison:='\'+ReadTeXCommand(S,P);
  end else if At('<') or At('>') or At('=') then begin Comparison:=S[P]; Inc(P); end;
  SignStart:=P;
  if At('-') or At('+') then begin Sign:=S[P]; Inc(P); end
  else if At('\') then Sign:='\'+ReadTeXCommand(S,P);
  First:=P; Whole:=TrimZeroes(Digits); DecimalAt:=P;
  HaveDecimal:=At('.') or At(','); Fraction:='';
  if HaveDecimal then begin Inc(P); Fraction:=Digits; end;
  if (Whole='') and (Fraction='') then Exit;
  if Whole='' then Whole:='0';
  Last:=P; Uncertainty:='';
  if At('(') then begin
    Inc(P); Uncertainty:=TrimZeroes(Digits);
    if not At(')') or (Uncertainty='') then Exit;
    Inc(P);
  end else if (Copy(S,P,2)='+-') or (Copy(S,P,3)='\pm') then begin
    if At('\') then Inc(P,3) else Inc(P,2);
    Uncertainty:=Digits; Other:='';
    if At('.') or At(',') then begin Inc(P); Other:=Digits; end;
    if (Uncertainty='') and (Other='') then Exit;
    I:=Length(Fraction)-Length(Other);
    if I<0 then Fraction:=Fraction+StringOfChar('0',-I)
    else Other:=Other+StringOfChar('0',I);
    Uncertainty:=TrimZeroes(Uncertainty+Other);
  end;
  if (Settings.Values['drop-uncertainty']='true') or
     ((Uncertainty='0') and (Settings.Values['retain-zero-uncertainty']<>'true')) then Uncertainty:='';
  ExpAt:=P; Exponent:=0; ExpSign:='';
  if (P<=N) and (S[P] in ['e','E','d','D']) then begin
    Inc(P); if At('+') or At('-') then begin ExpSign:=S[P]; Inc(P); end;
    Power:=TrimZeroes(Digits);
    if (Power='') or (Length(Power)>8) then Exit;
    Exponent:=StrToIntDef(ExpSign+Power,0);
  end;
  if P<=N then Exit;
  NormalizeMantissa(Whole,Fraction,Exponent,Settings,Uncertainty='');
  Zero:=(Whole='0') and (FirstNonZero(Fraction)>Length(Fraction));
  if (Sign='+') and (Settings.Values['retain-explicit-plus']<>'true') then Sign:='';
  if (Sign='-') and Zero and (Settings.Values['retain-negative-zero']<>'true') then Sign:='';
  if (Sign='') and (Settings.Values['print-mantissa-implicit-plus']='true') then Sign:='+';
  if (Whole='0') and (Settings.Values['print-zero-integer']='false') then Whole:='';
  Decimal:=Settings.Option('output-decimal-marker','.'); if Decimal=',' then Decimal:='{,}';
  Separator:=Settings.Option('group-separator','\,'); Group:=Settings.Values['group-digits'];
  if Separator=',' then Separator:='{,}';
  Minimum:=Max(1,StrToIntDef(Settings.Values['group-minimum-digits'],5));
  Initial:=Max(1,StrToIntDef(Settings.Values['digit-group-size'],3)); Step:=Initial;
  Initial:=Max(1,StrToIntDef(Settings.Values['digit-group-first-size'],Initial));
  Step:=Max(1,StrToIntDef(Settings.Values['digit-group-other-size'],Step));
  Separate:=(Uncertainty<>'') and (Settings.Values['uncertainty-mode']='separate');
  Power:='';
  if (Exponent<>0) or (Settings.Values['print-zero-exponent']='true') then begin
    Power:=IntToStr(Exponent);
    if (Exponent>=0) and ((Settings.Values['print-exponent-implicit-plus']='true') or
       ((ExpSign='+') and (Settings.Values['retain-explicit-plus']='true'))) then Power:='+'+Power;
  end;
  if Comparison<>'' then begin
    Comparison:='\mathord{'+Comparison+'}';
    if Sign<>'' then Sign:='\mathord{'+Sign+'}';
  end;
  Result:=Token(Comparison,1,SignStart);
  Body:=Token(Sign,SignStart,First);
  if (Power='') or (Whole<>'1') or (Fraction<>'') or (Settings.Values['print-unity-mantissa']<>'false') then begin
    Body:=Body+Grouped(Whole,False,First,DecimalAt);
    if (Fraction='') and not (HaveDecimal and (Settings.Values['retain-explicit-decimal-marker']='true')) then Decimal:='';
    Body:=Body+Token(Decimal,DecimalAt,DecimalAt+Ord(HaveDecimal))+Grouped(Fraction,True,DecimalAt+Ord(HaveDecimal),Last);
    if Separate then begin
      I:=Length(Fraction); N:=Length(Uncertainty);
      if I>=N then Uncertainty:=StringOfChar('0',I+1-N)+Uncertainty;
      N:=Length(Uncertainty)-I;
      Body:=Body+'\pm '+Token(Grouped(Copy(Uncertainty,1,N),False,0,0)+Decimal+Grouped(Copy(Uncertainty,N+1,MaxInt),True,0,0),Last,ExpAt);
      if Power<>'' then Body:='('+Body+')';
    end else begin
      if Uncertainty<>'' then Uncertainty:='('+Uncertainty+')';
      Body:=Body+Token(Uncertainty,Last,ExpAt);
    end;
    if Power<>'' then Body:=Body+Settings.Option('exponent-product','\times')+' ';
  end;
  if Power<>'' then Body:=Body+Token('10',ExpAt,Min(ExpAt+1,P))+'^{'+Token(Power,ExpAt+1,P)+'}'
  else Body:=Body+Token('',ExpAt,P);
  Result:=Result+Body;
end;
