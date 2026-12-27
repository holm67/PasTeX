{ SPDX-License-Identifier: GPL-3.0-or-later }
type TTestArguments=array[1..3] of string;

function KernelRegister(Registry:TMacroRegistry; const Name:string; out Kind:TQuantityKind):Boolean; forward;

function ToggleValue(const Name:string; Registry:TMacroRegistry; out Value:Boolean):Boolean;
var Info:TMacroInfo;
begin
  Info:=Registry.Find(TogglePrefix+Name);
  Result:=(Info<>nil) and (Info.PreviewAdapter='condition');
  if Result then Value:=Info.Body='\iftrue';
end;

{ String predicates compare unexpanded tokens. TeX coalesces whitespace and
  discards the separator after a control word before detokenization. }
function TestString(const Source:string):string;
var P,N,A:Integer; Token:string;
begin
  P:=1; N:=0; SetLength(Result,Length(Source)*2);
  while P<=Length(Source) do begin
    case Source[P] of
      '%':begin
        while (P<=Length(Source)) and (Source[P]<>#10) do Inc(P);
        SkipTeXSpace(Source,P);
      end;
      ' ',#9,#10,#13:begin Inc(N); Result[N]:=' '; SkipTeXSpace(Source,P); end;
      '\':begin
        A:=P; Token:=ReadTeXCommand(Source,P);
        Move(Source[A],Result[N+1],P-A); Inc(N,P-A);
        if (Token<>'') and (Token[1] in ['a'..'z','A'..'Z','@']) then begin
          Inc(N); Result[N]:=' '; SkipTeXSpace(Source,P);
        end;
      end;
      else begin Inc(N); Result[N]:=Source[P]; Inc(P); end;
    end;
  end;
  SetLength(Result,N);
end;

function ToolboxExpression(const Test:string; Registry:TMacroRegistry;
  Mode:TTeXConditionalMode; out Value:Boolean):Boolean;
var P:Integer;
  function Take(const Word:string):Boolean;
  begin
    SkipTeXSpace(Test,P); Result:=Copy(Test,P,Length(Word))=Word;
    if Result then Inc(P,Length(Word));
  end;
  function Expression(Depth:Integer; out Truth:Boolean):Boolean;
  var Negate,Term,AndTerm,Closed:Boolean; Op,Arg:string; Q,A,B:Integer;
  begin
    Result:=False; AndTerm:=True; Truth:=True;
    if Depth>=32 then Exit;
    repeat
      Negate:=False; while Take('not') do Negate:=not Negate;
      if Take('(') then begin
        if not Expression(Depth+1,Term) or not Take(')') then Exit;
      end else begin
        Op:=Copy(Test,P,4); Inc(P,4);
        Arg:=ReadTeXGroup(Test,P,'{','}',False,@Closed); if not Closed then Exit;
        case Op of
          'bool':if not FlagValue(Arg,Registry,Mode,Term) then Exit;
          'togl':if not ToggleValue(Arg,Registry,Term) then Exit;
          'test':begin
            Arg:=Trim(Arg)+'{1}{0}'; Q:=1;
            if not ReadEngineConditional(Arg,Registry.Engine,Q,A,B,Registry,Mode) or
               (Q<=Length(Arg)) or (B<>A+1) then Exit;
            Term:=Arg[A]='1';
          end;
          else Exit;
        end;
      end;
      if Negate then Term:=not Term;
      { etoolbox reduces and/or in input order inside each pair of parentheses. }
      if AndTerm then Truth:=Truth and Term else Truth:=Truth or Term;
      AndTerm:=Take('and');
      if not AndTerm and not Take('or') then Break;
    until False;
    Result:=True;
  end;
begin
  if Length(Test)>65536 then Exit(False);
  P:=1; Result:=Expression(0,Value) and (P>Length(Test));
end;

function ToolboxValue(const Command:string; const Args:TTestArguments; Registry:TMacroRegistry;
  Mode:TTeXConditionalMode; out Value:Boolean):Boolean;
var Key,Other,Op,Expr,Prefix:string; Number,P:Integer; Info,Second:TMacroInfo;
    Defined,HasBody,ByName,Dimensional:Boolean; Kind:TQuantityKind; Metric:TLengthMetric;
  function ReadName(const Argument:string; out Name:string):Boolean;
  var Q:Integer;
  begin
    if ByName then begin
      Name:=Argument;
      if Pos('\',Name)>0 then begin
        if not Registry.ExpandDefinitionBody(Argument,Name) then Exit(False);
        Name:=Trim(Name);
      end;
      Exit((Name<>'') and (Pos('\',Name)=0));
    end;
    Q:=1; SkipTeXSpace(Argument,Q); Name:=ReadTeXCommand(Argument,Q); SkipTeXSpace(Argument,Q);
    Result:=(Name<>'') and (Q>Length(Argument));
  end;
begin
  Result:=False;
  Key:=Args[1];
  case Command of
    'ifbool','notbool':begin
      if not FlagValue(Key,Registry,Mode,Value) then Exit;
      if Command='notbool' then Value:=not Value;
    end;
    'iftoggle','nottoggle':begin
      if not ToggleValue(Key,Registry,Value) then Exit;
      if Command='nottoggle' then Value:=not Value;
    end;
    'ifboolexpr','ifboolexpe':Exit(ToolboxExpression(Key,Registry,Mode,Value));
    'ifstrempty':Value:=TestString(Key)='';
    'ifblank','notblank':Value:=(Trim(TestString(Key))='') xor (Command='notblank');
    'ifstrequal':Value:=TestString(Key)=TestString(Args[2]);
    'ifnumodd':begin
      if not ResolveIntegerOperand('\numexpr '+Key+'\relax',Registry,Number) then Exit;
      Value:=Odd(Number);
    end;
    'ifnumcomp','ifnumequal','ifnumgreater','ifnumless',
    'ifdimcomp','ifdimequal','ifdimgreater','ifdimless':begin
      Dimensional:=Command[3]='d';
      if Dimensional then Prefix:='\dimexpr ' else Prefix:='\numexpr ';
      Other:=Args[2];
      case Copy(Command,6,MaxInt) of
        'comp':begin Op:=Trim(Other); Other:=Args[3]; end;
        'equal':Op:='=';
        'greater':Op:='>';
        'less':Op:='<';
      end;
      if (Length(Op)<>1) or not (Op[1] in ['=','<','>']) then Exit;
      Expr:=Prefix+Key+'\relax'+Op+Prefix+Other+'\relax'; P:=1;
      Exit(ReadRelation(Expr,P,Registry,Dimensional,False,Value) and (P>Length(Expr)));
    end;
    else begin
      ByName:=(Copy(Command,3,2)='cs') or (Command='ifltxcounter');
      if not ReadName(Args[1],Key) then Exit;
      if Command='ifltxcounter' then Key:='c@'+Key;
      Info:=Registry.Find(Key);
      Defined:=Registry.IsDefined(Key);
      HasBody:=Defined and (Info<>nil) and Info.Expandable;
      if Command='ifltxcounter' then Op:='counter'
      else if ByName then Op:=Copy(Command,5,MaxInt)
      else if Command='ifundef' then Op:='undef'
      else if Command='ifdef' then Op:='def'
      else Op:=Copy(Command,6,MaxInt);
      case Op of
        'def':Value:=Defined;
        'undef':Value:=not Defined or (Key='relax');
        'counter','length','dimen':begin
          { etoolbox examines the allocated register, not TeX parameters such as \parskip. }
          if Info<>nil then begin Value:=Info.IsRegister and Defined; Kind:=Info.RegisterKind; end
          else if BoxMetric(Key,Metric) then begin Kind:=qDimension; Value:=Defined; end
          else Value:=KernelRegister(Registry,Key,Kind);
          if Value then case Op of
            'counter':Value:=Kind=qInteger;
            'length':Value:=Kind=qGlue;
            'dimen':Value:=Kind=qDimension;
          end;
        end;
        'macro':Value:=HasBody;
        'param':Value:=HasBody and (Info.ArgCount>0);
        'protected':Value:=HasBody and Info.ProtectExpansion;
        'empty','void':Value:=(HasBody and (Info.ArgCount=0) and (Info.Body='')) or
          ((Op='void') and (not Defined or (Key='relax')));
        'string':Value:=HasBody and (TestString(Info.Body)=TestString(Args[2]));
        'equal','strequal':begin
          if not ReadName(Args[2],Other) then Exit;
          Second:=Registry.Find(Other);
          if Op='equal' then Value:=Defined and Registry.IsDefined(Other) and (Key<>'relax') and
            (Other<>'relax') and SameMeaning('\'+Key,'\'+Other,Registry)
          else Value:=HasBody and (Second<>nil) and Second.Expandable and
            (TestString(Info.Body)=TestString(Second.Body));
        end;
        else Exit;
      end;
    end;
  end;
  Result:=True;
end;
