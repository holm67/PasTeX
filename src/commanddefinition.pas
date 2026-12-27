unit CommandDefinition;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses TeXMacros;
type
  TDefinitionArgument=TDocumentParameter;
  TDefinitionArguments=TDocumentParameters;
  TCommandDefinition=record
    Name,Parameters,Body,Command,Signature:string;
    Arguments:TDefinitionArguments;
    Starred:Boolean;
    NameStart,NameEnd,BodyStart,BodyEnd:Integer;
  end;
function ReadCommandDefinition(const Source:string; out Definition:TCommandDefinition):Boolean;
procedure SetArgumentType(var Arg:TDefinitionArgument; Optional:Boolean; const Value:string);
function DefinitionParameterCount(const Body:string):Integer;
function DefinitionArgumentsSource(const Source:string; const Arguments:TDefinitionArguments):string;
function DefinitionDeleteArgument(const Source:string; Index:Integer):string;
function DefinitionMoveArgument(const Source:string; Index,Destination:Integer):string;
function DefinitionEnsureArguments(const Source:string; Minimum:Integer):string;
function DefinitionChangeKind(const Source,Command:string):string;
implementation
uses SysUtils;
procedure SetArgumentType(var Arg:TDefinitionArgument; Optional:Boolean; const Value:string);
var OldKind:Char;
begin
  OldKind:=Arg.Kind;
  if (Arg.Kind in ScriptParameters) and Optional then Arg.Kind:='E'
  else if Arg.Kind in DelimitedParameters then begin
    if Optional then Arg.Kind:='D' else Arg.Kind:='r';
  end else if Optional then Arg.Kind:='O' else Arg.Kind:='m';
  if Optional then Arg.DefaultValue:=Value else Arg.DefaultValue:='';
  if Arg.Kind<>OldKind then Arg.Spec:='';
end;
function DefinitionParameterCount(const Body:string):Integer;
var P:Integer;
begin
  Result:=0; P:=1;
  while P<=Length(Body) do begin
    if Body[P]='%' then begin while (P<=Length(Body)) and not (Body[P] in [#10,#13]) do Inc(P); Continue; end;
    if Body[P]='\' then begin
      if not SkipTeXLiteral(Body,P) then ReadTeXCommand(Body,P);
      Continue;
    end;
    if (Body[P]='#') and (P<Length(Body)) then begin
      if Body[P+1]='#' then begin Inc(P,2); Continue; end;
      if (Body[P+1] in ['1'..'9']) and (Ord(Body[P+1])-Ord('0')>Result) then Result:=Ord(Body[P+1])-Ord('0');
    end;
    Inc(P);
  end;
end;
function ReadCommandDefinition(const Source:string; out Definition:TCommandDefinition):Boolean;
var P,A,I,Arguments,SignatureStart:Integer; Command,Value:string; GlobalDefinition,Delimited:Boolean;
    Param,Entry:TDocumentParameter;
  procedure Add(Kind:Char; const DefaultValue,Spec:string);
  var N:Integer;
  begin
    N:=Length(Definition.Arguments); if N>=9 then Exit;
    SetLength(Definition.Arguments,N+1); Definition.Arguments[N].Kind:=Kind;
    Definition.Arguments[N].DefaultValue:=DefaultValue; Definition.Arguments[N].Spec:=Spec;
    Definition.Arguments[N].DefaultStart:=-1; Definition.Arguments[N].DefaultEnd:=-1;
    if Kind in DelimitedParameters+ScriptParameters then Definition.Parameters:=Definition.Parameters+Param.Opening+'#'+IntToStr(N+1)+Param.Closing
    else if Kind in OptionalParameters then Definition.Parameters:=Definition.Parameters+'[#'+IntToStr(N+1)+']'
    else Definition.Parameters:=Definition.Parameters+'{#'+IntToStr(N+1)+'}';
  end;
begin
  Result:=False; Definition:=Default(TCommandDefinition); P:=1;
  Command:=ReadTeXDefinitionCommand(Source,P,GlobalDefinition);
  if not ((Command='def') or (Command='gdef') or (Command='edef') or (Command='xdef') or
    (Command='newcommand') or (Command='renewcommand') or (Command='providecommand') or
    (Command='DeclareRobustCommand') or (Command='DeclareMathOperator') or
    IsDocumentCommand(Command)) then Exit;
  Definition.Command:=Command; Definition.Starred:=Copy(Source,P,1)='*';
  if Definition.Starred then Inc(P); SkipTeXSpace(Source,P);
  if Copy(Source,P,1)='{' then Inc(P); SkipTeXSpace(Source,P);
  if Copy(Source,P,1)<>'\' then Exit;
  Inc(P); Definition.NameStart:=P-1; A:=P;
  while (P<=Length(Source)) and (Source[P] in ['a'..'z','A'..'Z','@']) do Inc(P);
  if P=A then Exit; Definition.NameEnd:=P-1; Definition.Name:=Copy(Source,A,P-A);
  if Copy(Source,P,1)='}' then Inc(P); SkipTeXSpace(Source,P);
  if (Command='def') or (Command='gdef') or (Command='edef') or (Command='xdef') then begin
    Delimited:=ReadPrimitiveParameters(Source,P,Arguments);
    Definition.Signature:=Copy(Source,Definition.NameEnd+1,P-Definition.NameEnd-1);
    if Delimited then Value:=StripTeXComments(Definition.Signature);
    for I:=1 to Arguments do begin
      Add('m','','m');
      if Delimited then begin
        Param:=PrimitiveParameter(Value,I);
        Definition.Arguments[I-1].Opening:=Param.Opening;
        Definition.Arguments[I-1].Closing:=Param.Closing;
      end;
    end;
    if Delimited then Definition.Parameters:=Value;
  end else begin
    Arguments:=0;
    if Copy(Source,P,1)='[' then begin
      Arguments:=StrToIntDef(ReadTeXGroup(Source,P,'[',']'),0); SkipTeXSpace(Source,P);
      if Arguments>9 then Arguments:=9;
      if Arguments<0 then Arguments:=0;
      if Copy(Source,P,1)='[' then begin
        A:=P; Value:=ReadTeXGroup(Source,P,'[',']'); Add('O',Value,'');
        Definition.Arguments[0].Opening:='['; Definition.Arguments[0].Closing:=']';
        Definition.Arguments[0].DefaultStart:=A; Definition.Arguments[0].DefaultEnd:=P-2;
      end;
    end else if Pos('DocumentCommand',Command)>0 then begin
      SignatureStart:=P; Value:=ReadTeXGroup(Source,P,'{','}');
      Definition.Signature:=Value;
      for Entry in DocumentParameters(Value,True) do begin
        Param:=Entry;
        if Length(Definition.Arguments)=9 then Exit;
        Add(Param.Kind,Param.DefaultValue,Param.Spec);
        if Param.DefaultStart>=0 then begin
          Inc(Param.DefaultStart,SignatureStart);
          Inc(Param.DefaultEnd,SignatureStart);
        end;
        Definition.Arguments[High(Definition.Arguments)]:=Param;
      end;
    end;
    while Length(Definition.Arguments)<Arguments do Add('m','','m');
  end;
  SkipTeXSpace(Source,P); if Copy(Source,P,1)<>'{' then Exit;
  Definition.BodyStart:=P; Definition.Body:=ReadTeXGroup(Source,P,'{','}'); Definition.BodyEnd:=P-2;
  Result:=(P<=Length(Source)+1) and (Copy(Source,P-1,1)='}');
end;
function DefinitionArgumentsSource(const Source:string; const Arguments:TDefinitionArguments):string;
var D:TCommandDefinition; I,Optional:Integer; Head,Spec,Command:string; AllRequired:Boolean;
  function ScriptGroup(var Index:Integer):string;
  var J,Last:Integer; Tokens,Defaults:string;
  begin
    J:=Index; Last:=-1; Tokens:=''; Defaults:='';
    while (J<=High(Arguments)) and (Arguments[J].Kind in ScriptParameters) and
      (Arguments[J].GroupFirst=Arguments[Index].GroupFirst) do begin
      if EndsTeXControlWord(Tokens) then Tokens:=Tokens+' ';
      Tokens:=Tokens+Arguments[J].Opening;
      if Arguments[J].Kind='E' then Last:=J;
      Inc(J);
    end;
    if Arguments[Index].ObeySpaces then Result:='!' else Result:='';
    if Last<0 then Result:=Result+'e{'+Tokens+'}'
    else begin
      while Index<=Last do begin
        if Arguments[Index].Kind='E' then Defaults:=Defaults+'{'+Arguments[Index].DefaultValue+'}'
        else Defaults:=Defaults+'{-NoValue-}';
        Inc(Index);
      end;
      Result:=Result+'E{'+Tokens+'}{'+Defaults+'}';
    end;
    Index:=J;
  end;
begin
  Result:=Source; if not ReadCommandDefinition(Source,D) or (Length(Arguments)>9) then Exit;
  if D.Command='DeclareMathOperator' then Exit;
  AllRequired:=True; Optional:=-1;
  for I:=0 to High(Arguments) do if Arguments[I].Kind<>'m' then begin AllRequired:=False; if Optional=-1 then Optional:=I else Optional:=-2; end;
  Command:=D.Command;
  if AllRequired and ((Command='def') or (Command='gdef') or (Command='edef') or (Command='xdef')) then begin
    Head:=Copy(Source,1,D.NameEnd);
    if Length(Arguments)>=Length(D.Arguments) then begin
      Head:=Head+D.Signature;
      for I:=Length(D.Arguments)+1 to Length(Arguments) do Head:=Head+'#'+IntToStr(I);
    end else if Length(Arguments)>0 then begin
      Head:=Head+D.Arguments[0].Opening;
      for I:=1 to High(Arguments) do Head:=Head+'#'+IntToStr(I)+D.Arguments[I-1].Closing;
      Head:=Head+'#'+IntToStr(Length(Arguments))+D.Arguments[High(D.Arguments)].Closing;
    end;
  end else if (Pos('DocumentCommand',Command)=0) and (AllRequired or ((Optional=0) and (Arguments[0].Kind='O'))) and
      not ((Command='def') or (Command='gdef') or (Command='edef') or (Command='xdef')) then begin
    Head:='\'+Command; if D.Starred then Head:=Head+'*'; Head:=Head+'{\'+D.Name+'}';
    if Length(Arguments)>0 then Head:=Head+'['+IntToStr(Length(Arguments))+']';
    if Optional=0 then Head:=Head+'['+Arguments[0].DefaultValue+']';
  end else begin
    if Pos('DocumentCommand',Command)=0 then begin
      if Command='renewcommand' then Command:='RenewDocumentCommand'
      else if (Command='providecommand') then Command:='ProvideDocumentCommand'
      else if (Command='def') or (Command='gdef') or (Command='edef') or (Command='xdef') then Command:='DeclareDocumentCommand'
      else Command:='NewDocumentCommand';
    end;
    Spec:=''; I:=0;
    while I<=High(Arguments) do begin
      if I>0 then Spec:=Spec+' ';
      if Arguments[I].Kind in ScriptParameters then begin Spec:=Spec+ScriptGroup(I); Continue; end;
      if Arguments[I].Spec<>'' then Spec:=Spec+Arguments[I].Spec
      else begin
        if Arguments[I].ObeySpaces and (Arguments[I].Kind in OptionalParameters) then Spec:=Spec+'!';
        Spec:=Spec+Arguments[I].Kind;
        if Arguments[I].Kind in DelimitedParameters then Spec:=Spec+Arguments[I].Opening+Arguments[I].Closing;
      end;
      if Arguments[I].Kind in ['O','D','R'] then Spec:=Spec+'{'+Arguments[I].DefaultValue+'}';
      Inc(I);
    end;
    Head:='\'+Command+'{\'+D.Name+'}{'+Spec+'}';
  end;
  Result:=Head+'{'+D.Body+Copy(Source,D.BodyEnd+1,MaxInt);
end;
function DefinitionChangeKind(const Source,Command:string):string;
var D:TCommandDefinition; Kind:string; I:Integer;
begin
  Result:=Source; if not ReadCommandDefinition(Source,D) then Exit;
  Kind:=Command;
  if Pos('DeclareMathOperator',Kind)=1 then begin
    if Length(D.Arguments)>0 then Exit;
    Exit('\'+Kind+'{\'+D.Name+'}{'+D.Body+'}');
  end;
  if Kind='def' then begin
    for I:=0 to High(D.Arguments) do if D.Arguments[I].Kind<>'m' then Exit;
    Result:='\def\'+D.Name;
    for I:=1 to Length(D.Arguments) do Result:=Result+'#'+IntToStr(I);
    Exit(Result+'{'+D.Body+'}');
  end;
  if IsDocumentCommand(Kind) then
    Exit(DefinitionArgumentsSource('\'+Kind+'{\'+D.Name+'}{}{'+D.Body+'}',D.Arguments));
  if (Kind<>'newcommand') and (Kind<>'renewcommand') and (Kind<>'providecommand') and (Kind<>'DeclareRobustCommand') then Exit;
  if D.Starred and (D.Command<>'DeclareMathOperator') then Kind:=Kind+'*';
  Result:=DefinitionArgumentsSource('\'+Kind+'{\'+D.Name+'}{'+D.Body+'}',D.Arguments);
end;
function DefinitionEnsureArguments(const Source:string; Minimum:Integer):string;
var D:TCommandDefinition; I,N:Integer;
begin
  Result:=Source; if not ReadCommandDefinition(Source,D) then Exit;
  N:=Length(D.Arguments); if Minimum<=N then Exit; if Minimum>9 then Minimum:=9;
  SetLength(D.Arguments,Minimum);
  for I:=N to Minimum-1 do begin D.Arguments[I].Kind:='m'; D.Arguments[I].Spec:='m'; end;
  Result:=DefinitionArgumentsSource(Source,D.Arguments);
end;
function RemapParameters(const Code:string; const Map:array of Integer):string;
var I,P,N:Integer;
begin
  Result:=''; P:=1;
  while P<=Length(Code) do begin
    if Code[P]='%' then begin
      I:=P; while (P<=Length(Code)) and not (Code[P] in [#10,#13]) do Inc(P);
      Result:=Result+Copy(Code,I,P-I); Continue;
    end;
    if Code[P]='\' then begin
      I:=P; if not SkipTeXLiteral(Code,P) then ReadTeXCommand(Code,P);
      Result:=Result+Copy(Code,I,P-I); Continue;
    end;
    if Copy(Code,P,2)='##' then begin Result:=Result+'##'; Inc(P,2); Continue; end;
    if (Code[P]='#') and (P<Length(Code)) and (Code[P+1] in ['1'..'9']) then begin
      N:=Ord(Code[P+1])-Ord('0'); Inc(P,2);
      if N<Length(Map) then N:=Map[N]; if N>0 then Result:=Result+'#'+IntToStr(N);
    end else begin Result:=Result+Code[P]; Inc(P); end;
  end;
end;
function RemapDefinition(const Source:string; var D:TCommandDefinition; const Map:array of Integer):string;
var I:Integer;
begin
  for I:=0 to High(D.Arguments) do D.Arguments[I].DefaultValue:=RemapParameters(D.Arguments[I].DefaultValue,Map);
  Result:=Copy(Source,1,D.BodyStart)+RemapParameters(D.Body,Map)+Copy(Source,D.BodyEnd+1,MaxInt);
  Result:=DefinitionArgumentsSource(Result,D.Arguments);
end;
function DefinitionDeleteArgument(const Source:string; Index:Integer):string;
var D:TCommandDefinition; I:Integer; Map:array[0..9] of Integer;
begin
  Result:=Source; if not ReadCommandDefinition(Source,D) or (Index<0) or (Index>=Length(D.Arguments)) then Exit;
  for I:=0 to 9 do begin Map[I]:=I; if I=Index+1 then Map[I]:=0 else if I>Index+1 then Dec(Map[I]); end;
  for I:=Index to High(D.Arguments)-1 do D.Arguments[I]:=D.Arguments[I+1]; SetLength(D.Arguments,Length(D.Arguments)-1);
  Result:=RemapDefinition(Source,D,Map);
end;
function DefinitionMoveArgument(const Source:string; Index,Destination:Integer):string;
var D:TCommandDefinition; Saved:TDefinitionArgument; I:Integer; Map:array[0..9] of Integer;
begin
  Result:=Source;
  if not ReadCommandDefinition(Source,D) or (Index<0) or (Destination<0) or
     (Index>=Length(D.Arguments)) or (Destination>=Length(D.Arguments)) or (Index=Destination) then Exit;
  for I:=0 to 9 do Map[I]:=I;
  Map[Index+1]:=Destination+1; Saved:=D.Arguments[Index];
  if Index<Destination then for I:=Index to Destination-1 do begin D.Arguments[I]:=D.Arguments[I+1]; Map[I+2]:=I+1; end
  else for I:=Index downto Destination+1 do begin D.Arguments[I]:=D.Arguments[I-1]; Map[I]:=I+1; end;
  D.Arguments[Destination]:=Saved;
  Result:=RemapDefinition(Source,D,Map);
end;
end.
