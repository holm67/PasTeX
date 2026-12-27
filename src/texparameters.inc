{ SPDX-License-Identifier: GPL-3.0-or-later }
{ A mathtools size modifier precedes the numbered arguments. Keep its
  exact source separate so #1 still denotes the first field. }
function TDelimiterMacro.ReadModifier(const S:string; var P:Integer; Limit:Integer):string;
var Q:Integer; Closed:Boolean;
begin
  Result:=''; Q:=P; SkipTeXSpace(S,Q);
  if Q>Limit then Exit;
  case S[Q] of
    '*':Inc(Q);
    '[':begin
      ReadTeXGroup(S,Q,'[',']',False,@Closed);
      if not Closed or (Q>Limit+1) then Exit;
    end;
    else Exit;
  end;
  Result:=Copy(S,P,Q-P); P:=Q;
end;

function TDelimiterMacro.SizedBody(const Modifier:string):string;
var P,A,B:Integer; Size,L,R,Mid:string;
begin
  P:=1; SkipTeXSpace(Modifier,P);
  L:=Parts.Opening; R:=Parts.Closing;
  if (P<=Length(Modifier)) and (Modifier[P]='*') then begin
    L:='\mathopen{}\mathclose{\left'+L+' '; R:='\right'+R+'}'; Mid:='\middle';
  end else begin
    Size:=Trim(ReadTeXGroup(Modifier,P,'[',']')); Mid:=Size;
    if Size<>'' then begin L:=Size+'l'+L; R:=Size+'r'+R; end
    else begin
      if L='.' then L:='' else L:='\mathopen'+L+' ';
      if R='.' then R:='' else R:='\mathclose'+R;
    end;
  end;
  Result:=Parts.Prefix+L+Body+R+Parts.Suffix;
  if Pos('\delimsize',Result)=0 then Exit;
  Size:=Result; A:=1; P:=1; Result:='';
  while P<=Length(Size) do
    if Size[P]='\' then begin
      B:=P;
      if ReadTeXCommand(Size,P)='delimsize' then begin
        Result:=Result+Copy(Size,A,B-A)+Mid; A:=P;
      end;
    end else Inc(P);
  Result:=Result+Copy(Size,A,MaxInt);
end;

{ In a plain TeX definition, tokens before #1 must match literally. Each
  following run of tokens terminates the argument immediately to its left. }
procedure NextParameterMark(const S:string; var P:Integer);
begin
  while P<=Length(S) do case S[P] of
    '\':ReadTeXCommand(S,P);
    '%':SkipTeXSpace(S,P);
    '{','}':Exit;
    '#':if (P<Length(S)) and (S[P+1] in ['1'..'9']) then Exit else Inc(P);
    else Inc(P);
  end;
end;

function ReadPrimitiveParameters(const Source:string; var P:Integer; out Count:Integer):Boolean;
var A:Integer;
begin
  Count:=0; Result:=False;
  repeat
    A:=P; NextParameterMark(Source,P);
    if P>A then Result:=True;
    if (P>Length(Source)) or (Source[P]<>'#') then Exit;
    if Ord(Source[P+1])-Ord('0')>Count then Count:=Ord(Source[P+1])-Ord('0');
    Inc(P,2);
  until P>Length(Source);
end;

function PrimitiveParameter(const Spec:string; Index:Integer):TDocumentParameter;
var P,A:Integer;
begin
  Result:=Default(TDocumentParameter); Result.Kind:='p'; P:=1;
  NextParameterMark(Spec,P);
  if Index=1 then Result.Opening:=Copy(Spec,1,P-1);
  while P<=Length(Spec) do begin
    A:=P+2; P:=A; NextParameterMark(Spec,P);
    if Ord(Spec[A-1])-Ord('0')=Index then begin
      Result.Closing:=Copy(Spec,A,P-A);
      Exit;
    end;
    Result.ObeySpaces:=True;
  end;
end;

function DocumentParameters(const Spec:string; CaptureSpec:Boolean):TDocumentParameters;
var P,Start,Count:Integer; Arg:TDocumentParameter;

  procedure Append;
  begin
    Inc(Count); Arg.Number:=Count; Result[Count-1]:=Arg;
  end;
  procedure Scripts;
  var Control:Char; I,First,ValueStart,Token,Value:Integer; Tokens,Defaults:string;
  begin
    Control:=Arg.Kind; Tokens:=ReadTeXGroup(Spec,P,'{','}');
    SkipTeXSpace(Spec,P); ValueStart:=P; Defaults:='';
    if Control='E' then Defaults:=ReadTeXGroup(Spec,P,'{','}');
    First:=Count; Token:=1; Value:=1;
    while (Token<=Length(Tokens)) and (Count<10) do begin
      Arg.Opening:=ReadTeXArgument(Tokens,Token);
      if Arg.Opening='' then Break;
      SkipTeXSpace(Defaults,Value);
      Arg.DefaultValue:=''; Arg.DefaultStart:=-1; Arg.DefaultEnd:=-1;
      Arg.Kind:='e';
      if Value<=Length(Defaults) then begin
        Arg.Kind:='E';
        if Defaults[Value]='{' then Arg.DefaultStart:=ValueStart+Value;
        Arg.DefaultValue:=ReadTeXArgument(Defaults,Value);
        if Arg.DefaultStart>=0 then Arg.DefaultEnd:=ValueStart+Value-2;
      end;
      Arg.GroupFirst:=First+1; Append;
    end;
    for I:=First to Count-1 do Result[I].GroupLast:=Count;
  end;
begin
  Result:=nil; P:=1; Count:=0;
  if Spec='' then Exit;
  SetLength(Result,Min(10,Length(Spec)));
  while (P<=Length(Spec)) and (Count<10) do begin
    Arg:=Default(TDocumentParameter); Arg.DefaultStart:=-1; Arg.DefaultEnd:=-1;
    SkipTeXSpace(Spec,P); Start:=P;
    while P<=Length(Spec) do begin
      Arg.Kind:=Spec[P]; Inc(P);
      case Arg.Kind of
        '!':Arg.ObeySpaces:=True;
        '>','<':ReadTeXGroup(Spec,P,'{','}');
        '+',' ',#9,#10,#13:;
        else Break;
      end;
      Arg.Kind:=#0; SkipTeXSpace(Spec,P);
    end;
    case Arg.Kind of
      #0:Break;
      'm':begin Arg.Opening:='{'; Arg.Closing:='}'; end;
      'o','O':begin Arg.Opening:='['; Arg.Closing:=']'; end;
      'd','D','r','R':begin
        Arg.Opening:=ReadTeXArgument(Spec,P); Arg.Closing:=ReadTeXArgument(Spec,P);
        if (Arg.Opening='') or (Arg.Closing='') then Break;
      end;
      's':Arg.Opening:='*';
      't':begin Arg.Opening:=ReadTeXArgument(Spec,P); if Arg.Opening='' then Break; end;
      'e','E':begin Scripts; Continue; end;
    end;
    if CaptureSpec then Arg.Spec:=Copy(Spec,Start,P-Start);
    if Arg.Kind in ['O','D','R'] then begin
      SkipTeXSpace(Spec,P); Arg.DefaultStart:=P;
      Arg.DefaultValue:=ReadTeXGroup(Spec,P,'{','}'); Arg.DefaultEnd:=P-2;
      if Arg.DefaultEnd<Arg.DefaultStart then Break;
    end else if Arg.Kind in ['o','d'] then begin
      Arg.DefaultStart:=P-1; Arg.DefaultEnd:=P-1;
    end;
    Append;
  end;
  SetLength(Result,Count);
end;

function ParameterDefault(const Arg:TDocumentParameter):string;
begin
  case Arg.Kind of
    'o','d','r','e':Result:='\NoValue';
    's','t':Result:='\BooleanFalse';
    else Result:=Arg.DefaultValue;
  end;
end;

{ Match a TeX token sequence without consuming a partial match. }
function MatchDelimiter(const S,Pattern:string; var Position:Integer; Limit:Integer;
  SkipTrailingSpace:Boolean=True):Boolean;
const Space=[' ',#9,#10,#13];
var P,Q:Integer; Name:string;
begin
  Result:=False;
  if (Position>Limit) or (Pattern='') then Exit;
  if not (Pattern[1] in Space) then begin
    if S[Position]<>Pattern[1] then Exit;
    if Length(Pattern)=1 then begin Inc(Position); Exit(True); end;
  end;
  P:=Position; Q:=1;
  while Q<=Length(Pattern) do begin
    if P>Limit then Exit;
    if Pattern[Q] in Space then begin
      if not (S[P] in Space) then Exit;
      SkipTeXSpace(S,P); SkipTeXSpace(Pattern,Q);
    end else if S[P]<>Pattern[Q] then Exit
    else if S[P]='\' then begin
      Name:=ReadTeXCommand(Pattern,Q);
      if ReadTeXCommand(S,P)<>Name then Exit;
      if (SkipTrailingSpace or (Q<=Length(Pattern))) and (Name<>'') and
         (Name[1] in ['A'..'Z','a'..'z','@']) then begin
        SkipTeXSpace(S,P); SkipTeXSpace(Pattern,Q);
      end;
    end else begin Inc(P); Inc(Q); end;
  end;
  if (P=Position) or (P>Limit+1) then Exit;
  Position:=P; Result:=True;
end;

{ Groups shield their contents. Document-command delimiters can nest.
  Plain TeX parameters end at the first complete delimiter sequence. }
function ReadParameterRange(const Source:string; Position,Limit:Integer; const Arg:TDocumentParameter;
  out Span:TArgumentRange; Literal:Boolean):Boolean;
var P,Q,D:Integer; Closed:Boolean;
begin
  Result:=False; Span:=Default(TArgumentRange); P:=Position;
  if (P<1) or (Limit>Length(Source)) then Exit;
  if not Arg.ObeySpaces then SkipTeXSpace(Source,P);
  Span.Opening:=P;
  if (Arg.Opening<>'') and not MatchDelimiter(Source,Arg.Opening,P,Limit,not (Arg.Kind in FlagParameters)) then Exit;
  if Arg.Kind in FlagParameters then begin Span.Finish:=P; Exit(True); end;
  if (Arg.Kind in ScriptParameters) or ((Arg.Kind='p') and (Arg.Closing='')) then begin
    SkipTeXSpace(Source,P);
    if (P>Limit) or (Source[P]='}') then Exit;
    Span.First:=P;
    if Source[P]='{' then begin
      ReadTeXGroup(Source,P,'{','}',Literal,@Closed); if not Closed then Exit;
      Inc(Span.First); Span.After:=P-1;
    end else begin ReadTeXArgument(Source,P,Literal); Span.After:=P; end;
    Span.Finish:=P; Exit(P<=Limit+1);
  end;
  Span.First:=P; D:=1;
  while P<=Limit do begin
    Q:=P;
    if MatchDelimiter(Source,Arg.Closing,P,Limit,Arg.Kind='p') then begin
      Dec(D);
      if D>0 then Continue;
      Span.After:=Q; Span.Finish:=P;
      { A single enclosing group contributes its contents to the argument. }
      if (Span.First<Span.After) and (Source[Span.First]='{') and
         (Source[Span.After-1]='}') then begin
        Q:=Span.First; ReadTeXGroup(Source,Q,'{','}',Literal,@Closed);
        if Closed and (Q=Span.After) then begin Inc(Span.First); Dec(Span.After); end;
      end;
      Exit(True);
    end;
    if (Arg.Kind<>'p') and MatchDelimiter(Source,Arg.Opening,P,Limit) then begin Inc(D); Continue; end;
    case Source[P] of
      '\':ReadTeXCommand(Source,P);
      '{':ReadTeXGroup(Source,P,'{','}',Literal);
      '}':Exit;
      '%':if Literal then Inc(P) else SkipTeXSpace(Source,P);
      else Inc(P);
    end;
  end;
end;

procedure TMacroInfo.SetSignature(const Spec:string; const Parsed:TDocumentParameters);
begin
  Signature:=Spec; FParameters:=Parsed;
  if Parsed=nil then FParameters:=DocumentParameters(Spec);
  ArgCount:=Length(FParameters);
  OptionalFirst:=(ArgCount>0) and (FParameters[0].Kind in OptionalParameters);
  if OptionalFirst then DefaultArgument:=FParameters[0].DefaultValue else DefaultArgument:='';
end;

{ Repeated declarations in one source share their immutable parameter lists. }
type TSignatureCache=array[0..7] of record
  Signature:string;
  Parameters:TDocumentParameters;
end;

procedure AssignSignature(Info:TMacroInfo; const Spec:string; var Cache:TSignatureCache);
var I:Integer;
begin
  I:=Length(Spec) mod Length(Cache);
  if Cache[I].Signature<>Spec then begin
    Cache[I].Signature:=Spec; Cache[I].Parameters:=DocumentParameters(Spec);
  end;
  Info.SetSignature(Cache[I].Signature,Cache[I].Parameters);
end;

function TMacroInfo.Parameter(Index:Integer):TDocumentParameter;
begin
  if (Index>0) and (Index<=Length(FParameters)) then Exit(FParameters[Index-1]);
  if DelimitedArguments then Exit(PrimitiveParameter(Signature,Index));
  Result:=Default(TDocumentParameter);
  if (Index=1) and OptionalFirst then begin
    Result.Kind:='O'; Result.Opening:='['; Result.Closing:=']'; Result.DefaultValue:=DefaultArgument;
  end else begin Result.Kind:='m'; Result.Opening:='{'; Result.Closing:='}'; end;
end;

{ Embellishments can occur in either order. Read them in source order,
  then use the declaration's argument numbers during expansion. }
function TMacroInfo.InvocationParameter(Index:Integer; const Source:string; Position,Limit:Integer;
  var Seen:TTeXArgumentSet):TDocumentParameter;
var I,Q:Integer;
begin
  Result:=Parameter(Index);
  if not (Result.Kind in ScriptParameters) then Exit;
  if not Result.ObeySpaces then SkipTeXSpace(Source,Position);
  for I:=Result.GroupFirst to Result.GroupLast do if not (I in Seen) then begin
    if Result.Number in Seen then Result:=FParameters[I-1];
    Q:=Position;
    if MatchDelimiter(Source,FParameters[I-1].Opening,Q,Limit) then begin
      Result:=FParameters[I-1]; Break;
    end;
  end;
  Include(Seen,Result.Number);
end;

function TMacroInfo.ReadFixedSuffix(const Source:string; var P:Integer; Limit:Integer):Boolean;
var Q:Integer;
begin
  Q:=P; SkipTeXSpace(Source,Q);
  Result:=MatchDelimiter(Source,Signature,Q,Limit);
  if Result then P:=Q;
end;

function TMacroInfo.HasLinkedDefaults:Boolean;
begin
  Result:=not DelimitedArguments and (Pos('#',Signature)>0);
end;

function TMacroInfo.ResolveDefaults(var Values:TTeXArgumentValues; Missing:TTeXArgumentSet;
  out Defaults:TTeXArgumentValues):Boolean;
var Template:TTeXArgumentValues; Dependent:TTeXArgumentSet; I,Pass:Integer; Changed:Boolean;
begin
  Result:=False; Dependent:=[];
  for I:=1 to ArgCount do begin
    Template[I]:=ParameterDefault(Parameter(I)); Defaults[I]:=Template[I];
    if Pos('#',Template[I])=0 then Continue;
    Include(Dependent,I);
    if I in Missing then Values[I]:='\NoValue';
  end;
  { The LaTeX kernel resolves chains of defaults in simultaneous passes.
    Explicit values stay fixed, even if their text contains a parameter token. }
  for Pass:=1 to ArgCount+1 do begin
    for I in Dependent do
      if not SubstituteTeXParameters(Template[I],Slice(Values,ArgCount),Defaults[I],65536,nil,False) then Exit;
    Changed:=False;
    for I in Dependent*Missing do
      if Values[I]<>Defaults[I] then begin Values[I]:=Defaults[I]; Changed:=True; end;
    if not Changed then Exit(True);
  end;
end;

function TMacroInfo.ReadArguments(const Source:string; var P:Integer; out Values:TTeXArgumentValues):Boolean;
var I,J,Q:Integer; Param:TDocumentParameter; Span:TArgumentRange; Missing,Seen:TTeXArgumentSet;
    Defaults:TTeXArgumentValues;
begin
  Result:=False; Q:=P; Missing:=[]; Seen:=[];
  if DelimitedArguments and (ArgCount=0) then Exit(ReadFixedSuffix(Source,P,Length(Source)));
  for J:=1 to ArgCount do begin
    Param:=InvocationParameter(J,Source,Q,Length(Source),Seen);
    if Param.Number>0 then I:=Param.Number else I:=J;
    if not (Param.Kind in SpecialParameters) then Values[I]:=ReadTeXArgument(Source,Q)
    else if ReadParameterRange(Source,Q,Length(Source),Param,Span) then begin
      if Param.Kind in FlagParameters then Values[I]:='\BooleanTrue'
      else Values[I]:=Copy(Source,Span.First,Span.After-Span.First);
      Q:=Span.Finish;
    end else if Param.Kind in ['p','r'] then Exit
    else begin Values[I]:=ParameterDefault(Param); Include(Missing,I); end;
  end;
  if (Missing<>[]) and HasLinkedDefaults and not ResolveDefaults(Values,Missing,Defaults) then Exit;
  P:=Q; Result:=True;
end;

function TMacroInfo.ArgumentTemplate(IncludeOptional:Boolean; out First:Integer):string;
var I:Integer; Arg:TDocumentParameter;
begin
  Result:=''; First:=-1;
  if HasLinkedDefaults then IncludeOptional:=False;
  if DelimitedArguments and (ArgCount=0) then Result:=Signature;
  for I:=1 to ArgCount do begin
    Arg:=Parameter(I);
    if (Arg.Kind in FlagParameters+['e']) or (not IncludeOptional and (Arg.Kind in OptionalParameters)) then Continue;
    Result:=Result+Arg.Opening;
    if EndsTeXControlWord(Arg.Opening) then Result:=Result+' ';
    if (Arg.Closing='') or ((Arg.Kind='p') and (Arg.Closing[1] in [' ',#9,#10,#13,'a'..'z','A'..'Z'])) then begin
      Result:=Result+'{'; Arg.Closing:='}'+Arg.Closing;
    end;
    if (First<0) and not (Arg.Kind in OptionalParameters) then First:=Length(Result);
    if Arg.Kind in OptionalParameters then Result:=Result+Arg.DefaultValue;
    Result:=Result+Arg.Closing;
  end;
  if DelimitedArguments and (Result<>'') then begin
    if ArgCount=0 then First:=Length(Result);
    if Result[1] in ['A'..'Z','a'..'z','@'] then begin Result:=' '+Result; Inc(First); end;
  end;
end;
