{ SPDX-License-Identifier: GPL-3.0-or-later }
function RegisterOutputCommand(const Name:string):Boolean;
begin
  case Name of
    'the','number','romannumeral','arabic','roman','Roman','alph','Alph','fnsymbol',
    '@arabic','@roman','@Roman','@alph','@Alph','@fnsymbol':Result:=True;
    else Result:=False;
  end;
end;

function ReadIntegerOperand(const Source:string; var P:Integer; AllowName:Boolean; Depth:Integer):Boolean;
var First,Q:Integer; Name:string; Digits:set of Char; Closed:Boolean;
  procedure SkipSigns;
  begin
    SkipTeXSpace(Source,P);
    while (P<=Length(Source)) and (Source[P] in ['+','-']) do begin Inc(P); SkipTeXSpace(Source,P); end;
  end;
  { Projection keeps source operands before the registry knows their values. }
  function Expression(Level:Integer):Boolean;
  var Q,First:Integer;
    function Term:Boolean;
    begin
      First:=P; SkipSigns;
      if Copy(Source,P,1)<>'(' then begin P:=First; Exit(ReadIntegerOperand(Source,P,True,Level+1)); end;
      Inc(P);
      Result:=Expression(Level+1) and (Copy(Source,P,1)=')');
      if Result then Inc(P);
    end;
  begin
    if (Level>=32) or not Term then Exit(False);
    repeat
      Q:=P; SkipTeXSpace(Source,Q);
      if (Q>Length(Source)) or not (Source[Q] in ['+','-','*','/']) then Break;
      P:=Q+1; if not Term then Exit(False);
    until False;
    if Copy(Source,Q,1)=')' then P:=Q;
    Result:=True;
  end;
begin
  Result:=False; if Depth>=32 then Exit;
  SkipSigns;
  if P>Length(Source) then Exit;
  if AllowName and (P<Length(Source)) and (Source[P]='#') and (Source[P+1] in ['1'..'9']) then
    begin Inc(P,2); Exit(True); end;
  if Source[P]='\' then begin
    Name:=ReadTeXCommand(Source,P);
    case Name of
      'count','the','number','romannumeral','@arabic','@roman','@Roman','@alph','@Alph','@fnsymbol':
        Exit(ReadIntegerOperand(Source,P,AllowName,Depth+1));
      'value','arabic','roman','Roman','alph','Alph','fnsymbol':begin
        ReadTeXGroup(Source,P,'{','}',False,@Closed); Exit(Closed);
      end;
      'numexpr':begin
        if not Expression(Depth+1) then Exit;
        Q:=P; SkipTeXSpace(Source,Q);
        if ReadTeXCommand(Source,Q)='relax' then P:=Q;
        Exit(True);
      end;
      else Exit(AllowName and (Name<>'') and (Name<>'relax'));
    end;
  end;
  case Source[P] of
    '"':begin Digits:=['0'..'9','A'..'F']; Inc(P); end;
    '''':begin Digits:=['0'..'7']; Inc(P); end;
    else Digits:=['0'..'9'];
  end;
  First:=P;
  while (P<=Length(Source)) and (Source[P] in Digits) do Inc(P);
  Result:=P>First;
end;

function NumberedRegister(const Name,Source:string; var P:Integer; out Key:string; out Kind:TQuantityKind):Boolean;
var Slot,Fraction:Integer;
begin
  case Name of
    'count':Kind:=qInteger;
    'dimen':Kind:=qDimension;
    'skip':Kind:=qGlue;
    'muskip':Kind:=qMathGlue;
    else Exit(False);
  end;
  SkipTeXSpace(Source,P);
  if not ReadTeXFactor(Source,P,Slot,Fraction,False) or (Slot>32767) then Exit(False);
  if Kind=qInteger then Key:='#'+IntToStr(Slot) else Key:='#'+Name+IntToStr(Slot);
  Result:=True;
end;

function TMacroRegistry.LengthValue(const Key:string; Kind:TQuantityKind; out Value:TTeXQuantity):Boolean;
var S:string; P,Skip:Integer; Metric:TLengthMetric;
begin
  if Kind=qMathGlue then begin
    Skip:=MathSkipIndex(Key);
    if Skip>0 then begin Value:=MathSkip(@FLengths,Skip); Exit(True); end;
  end;
  if (Kind=qDimension) and BoxMetric(Key,Metric) then begin
    Value:=Default(TTeXQuantity); Value.Kind:=Kind; Value.Value:=FLengths.Values[Metric]; Exit(True);
  end;
  S:=''; if FRegisters<>nil then S:=FRegisters.Values[Key];
  if S='' then begin
    if LayoutMetric(Key,Metric) and FLengths.MetricValue(Metric,Value) then Exit(True);
    Value:=Default(TTeXQuantity); Value.Kind:=Kind; Exit(True);
  end;
  P:=1; Result:=ReadTeXQuantity(S,P,Default(TLengthContext),Kind,Value) and (P>Length(S));
end;

function TMacroRegistry.LookupQuantity(const Name,Source:string; var Position:Integer; out Value:TTeXQuantity):Boolean;
var P:Integer; Key:string; Kind:TQuantityKind; Info:TMacroInfo; Closed:Boolean; Metric:TLengthMetric;
begin
  Result:=False; P:=Position; Kind:=qInteger; Value:=Default(TTeXQuantity);
  if Name='value' then begin
    Key:='c@'+Trim(ReadTeXGroup(Source,P,'{','}',False,@Closed));
    if not Closed then Exit;
  end else if not NumberedRegister(Name,Source,P,Key,Kind) then begin
    Key:=RegisterKey(Name,@Kind);
    if Key='' then begin
      Info:=Find(Name);
      if (Info=nil) or not Info.Expandable or Info.Undefined or (Info.ArgCount<>0) or
         (Info.Body='') or (FOperandDepth>=16) then Exit;
      Inc(FOperandDepth);
      try
        P:=1;
        if ReadTeXQuantity(Info.Body,P,FLengths,qDimension,Value) then begin
          SkipTeXSpace(Info.Body,P); if P>Length(Info.Body) then Exit(True);
        end;
        Value:=Default(TTeXQuantity); Exit(TryStrToInt(Trim(Info.Body),Value.Value) and (Value.Value<>Low(Integer)));
      finally Dec(FOperandDepth); end;
    end;
  end;
  { A draft can have narrower lines or a different local baseline. }
  if (Key=Name) and (Kind in [qDimension,qGlue]) and LayoutMetric(Key,Metric) and
    not (Metric in FLengths.Modified) then Exit;
  if Kind=qInteger then Result:=RegisterValue(Key,Value.Value)
  else Result:=LengthValue(Key,Kind,Value);
  if Result then Position:=P;
end;

function ReadLengthOutput(const Source:string; var P:Integer; Registry:TMacroRegistry; out Amount:TTeXQuantity):Boolean;
var Context:TLengthContext; Q:Integer; Options:TLengthOptions;
begin
  Q:=P; SkipTeXSpace(Source,Q);
  if (Q>Length(Source)) or (Source[Q]<>'\') or (Copy(Source,Q,8)='\numexpr') then Exit(False);
  Options:=[loInternal];
  if Registry=nil then begin Context:=FontLengths(10,345); Include(Options,loProjection); end
  else Context:=Registry.FLengths;
  Result:=ReadTeXQuantity(Source,Q,Context,qDimension,Amount,Options) and (Amount.Kind<>qInteger);
  if Result then P:=Q;
end;

function SkipTeXRegisterOutput(const Source:string; var Position:Integer; Registry:TMacroRegistry):Boolean;
var P:Integer; Name:string; Closed:Boolean; Amount:TTeXQuantity;
begin
  P:=Position; Name:=ReadTeXCommand(Source,P); Result:=False;
  if not RegisterOutputCommand(Name) then Exit;
  if (Registry<>nil) and not UsesStandardDefinition(Registry.Find(Name)) then Exit;
  if (Name='the') or (Name='number') or (Name='romannumeral') or (Name[1]='@') then
    Result:=ReadLengthOutput(Source,P,Registry,Amount) or ReadIntegerOperand(Source,P,True)
  else begin ReadTeXGroup(Source,P,'{','}',False,@Closed); Result:=Closed; end;
  if Result then Position:=P;
end;

function ReadTeXRegisterAssignment(const Source:string; var Position:Integer; out Assignment:TTeXRegisterAssignment;
  Registry:TMacroRegistry; Projection:Boolean):Boolean;
var P,First,Q:Integer; Command,Register,Name:string; AllowName:Boolean;
    Context:TLengthContext; Amount:TTeXQuantity; Options:TLengthOptions; Metric:TLengthMetric;
  function Group(OpenChar,CloseChar:Char; out Value:string):Boolean;
  var Closed:Boolean;
  begin
    Value:=ReadTeXGroup(Source,P,OpenChar,CloseChar,False,@Closed);
    Result:=Closed;
  end;
begin
  Result:=False; P:=Position; Command:=ReadTeXCommand(Source,P);
  Assignment:=Default(TTeXRegisterAssignment);
  if Command='global' then begin
    Assignment.Global:=True; SkipTeXSpace(Source,P); Command:=ReadTeXCommand(Source,P);
  end;
  if (Command='') or RegisterOutputCommand(Command) then Exit;
  case Command of
    'newcounter','setcounter','addtocounter','stepcounter','refstepcounter':begin
      Assignment.Global:=True;
      if not Group('{','}',Name) then Exit;
      Name:=Trim(Name); if (Name='') or (Pos('=',Name)>0) then Exit;
      Assignment.Name:='c@'+Name;
      case Command of
        'newcounter':begin
          Assignment.Operation:=ioDeclare;
          First:=P; SkipTeXSpace(Source,P);
          if Copy(Source,P,1)='[' then begin
            if not Group('[',']',Name) then Exit;
            if Trim(Name)<>'' then Assignment.Parent:='c@'+Trim(Name);
          end else P:=First;
        end;
        'setcounter','addtocounter':begin
          if Command='addtocounter' then Assignment.Operation:=ioAdd;
          if Command='setcounter' then Assignment.Operation:=ioSet;
          if not Group('{','}',Assignment.Operand) then Exit;
        end;
        else Assignment.Operation:=ioStep;
      end;
    end;
    'setlength','addtolength':begin
      Register:=Trim(ReadTeXArgument(Source,P)); Q:=1; Name:=ReadTeXCommand(Register,Q);
      if (Name='') or (Q<=Length(Register)) then Exit;
      if Projection then Assignment.Name:=Name
      else if Registry<>nil then Assignment.Name:=Registry.RegisterKey(Name,@Assignment.Kind);
      if (Assignment.Name='') or ((Assignment.Kind=qInteger) and not Projection) then Exit;
      if Command='setlength' then Assignment.Operation:=ioSet else Assignment.Operation:=ioAdd;
      if not Group('{','}',Assignment.Operand) then Exit;
    end;
    'newcount','countdef','newlength','newdimen','dimendef','newskip','skipdef','newmuskip','muskipdef':begin
      case Command of
        'newlength','newskip','skipdef':Assignment.Kind:=qGlue;
        'newdimen','dimendef':Assignment.Kind:=qDimension;
        'newmuskip','muskipdef':Assignment.Kind:=qMathGlue;
      end;
      Register:=Trim(ReadTeXArgument(Source,P)); Q:=1; Assignment.Name:=ReadTeXCommand(Register,Q);
      if Q<=Length(Register) then Exit;
      if Assignment.Name='' then Exit;
      if Copy(Command,1,3)='new' then begin Assignment.Operation:=ioAllocate; Assignment.Global:=True; end
      else begin
        Assignment.Operation:=ioBind; SkipTeXSpace(Source,P);
        if Copy(Source,P,1)='=' then Inc(P);
        First:=P; if not ReadIntegerOperand(Source,P,True) then Exit;
        Assignment.Operand:=Copy(Source,First,P-First);
      end;
    end;
    else begin
      Register:=Command;
      case Command of
        'advance','multiply','divide':begin
          if Command='advance' then Assignment.Operation:=ioAdd
          else if Command='multiply' then Assignment.Operation:=ioMultiply else Assignment.Operation:=ioDivide;
          SkipTeXSpace(Source,P); Register:=ReadTeXCommand(Source,P);
        end;
        else Assignment.Operation:=ioSet;
      end;
      if not NumberedRegister(Register,Source,P,Assignment.Name,Assignment.Kind) then begin
        if Registry<>nil then Assignment.Name:=Registry.RegisterKey(Register,@Assignment.Kind);
        if Assignment.Name='' then begin
          if not Projection or (Register='') then Exit;
          Assignment.Name:=Register;
        end;
        if Assignment.Operation=ioSet then Command:='';
      end;
      SkipTeXSpace(Source,P);
      AllowName:=(Registry<>nil) or (Copy(Assignment.Name,1,1)='#') or (Assignment.Operation<>ioSet) or
        LayoutMetric(Register,Metric) or BoxMetric(Register,Metric);
      if Assignment.Operation=ioSet then begin
        if Copy(Source,P,1)='=' then begin Inc(P); AllowName:=True; end;
      end else if Copy(Source,P,2)='by' then Inc(P,2);
      First:=P;
      if (Assignment.Operation in [ioSet,ioAdd]) and ((Assignment.Kind<>qInteger) or (Projection and (Register<>'count'))) then begin
        Options:=[];
        if Projection then begin
          Q:=P; ReadTeXSign(Source,Q);
          if Copy(Source,Q,1)='\' then begin
            Name:=ReadTeXCommand(Source,Q);
            if not AllowName and (Name<>'dimexpr') and (Name<>'glueexpr') and
               (Name<>'muexpr') and (Name<>'numexpr') then Exit;
            if (Name<>'numexpr') and (Name<>'value') and (Name<>'count') then Include(Options,loProjection);
          end else if LayoutMetric(Register,Metric) or BoxMetric(Register,Metric) or
            (Register='dimen') or (Register='skip') then Include(Options,loProjection);
          Context:=FontLengths(10,345);
          Context.Known:=[Low(TLengthMetric)..High(TLengthMetric)]; Assignment.Kind:=qGlue;
        end
        else if Registry<>nil then Context:=Registry.FLengths else Context:=Default(TLengthContext);
        if not ReadTeXQuantity(Source,P,Context,Assignment.Kind,Amount,Options) then begin
          if not Projection or (not ReadTeXQuantity(Source,P,Context,qMathGlue,Amount,Options) and
            not ReadIntegerOperand(Source,P,AllowName)) then Exit;
        end;
      end else if not ReadIntegerOperand(Source,P,AllowName) then Exit;
      Assignment.Operand:=Copy(Source,First,P-First);
    end;
  end;
  if (Registry<>nil) and (Command<>'') and not UsesStandardDefinition(Registry.Find(Command)) then Exit;
  Position:=P; Assignment.Command:=Command; Result:=True;
end;

function ReadTeXDeclaration(const Source:string; var Position:Integer; Registry:TMacroRegistry; Layout:PBoolean):Boolean;
var Assignment:TTeXRegisterAssignment; P:Integer; Metric:TLengthMetric;
begin
  if Layout<>nil then Layout^:=False;
  if ReadTeXDefinition(Source,Position) or ReadTeXSwitch(Source,Position,Registry) then Exit(True);
  P:=Position; Result:=ReadTeXRegisterAssignment(Source,P,Assignment,Registry);
  if not Result then Exit;
  if Layout<>nil then Layout^:=(Assignment.Kind in [qDimension,qGlue]) and LayoutMetric(Assignment.Name,Metric);
  Position:=P;
end;

function DocumentCounterIndex(const Name:string):Integer;
var I:Integer;
begin
  for I:=0 to High(DocumentCounterNames) do if DocumentCounterNames[I]=Name then Exit(I);
  Result:=-1;
end;

procedure TMacroRegistry.TrackDocumentCounters;
begin FTrackDocumentCounters:=True; end;

function TMacroRegistry.DocumentRegister(const Name:string):Integer;
begin
  Result:=-1;
  if FTrackDocumentCounters and (Length(Name)>2) and (Name[1]='c') and (Name[2]='@') then
    Result:=DocumentCounterIndex(Copy(Name,3,MaxInt));
end;

function TMacroRegistry.IntegerValue(const Name:string; out Value:Integer):Boolean;
var Index:Integer;
begin
  Index:=SectionRegister(Name);
  if Index>=0 then begin
    if Index=Length(SectionNames) then Value:=FSections.NumberDepth else Value:=FSections.Values[Index];
    Exit(True);
  end;
  Index:=DocumentRegister(Name);
  if Index>=0 then begin Value:=FDocumentCounters[Index]; Exit(True); end;
  Value:=0; Result:=(FRegisters<>nil) and TryStrToInt(FRegisters.Values[Name],Value);
end;

function TMacroRegistry.CounterValue(const Name:string):Integer;
begin IntegerValue('c@'+Name,Result); end;

function TMacroRegistry.CounterRepresentation(const Name,Default:string):string;
var Command,Expanded:string; Info:TMacroInfo;
begin
  Result:=Default; Command:='the'+Name; Info:=Find(Command);
  if (Info<>nil) and (Info.PackageSource='') and Info.Expandable and not Info.Undefined and (Info.ArgCount=0) and
     (Info.CounterRegister='') and
     ExpandDefinitionBody('\'+Command,Expanded) and (Pos('\',Expanded)=0) then Result:=Expanded;
end;

function TMacroRegistry.SectionRegister(const Name:string):Integer;
begin
  Result:=-1;
  if not FSections.Enabled or (Length(Name)<3) or (Name[1]<>'c') or (Name[2]<>'@') then Exit;
  if Name='c@secnumdepth' then Exit(Length(SectionNames));
  Result:=SectionIndex(Copy(Name,3,MaxInt));
  if (Result=1) and not FSections.Chapters then Result:=-1;
end;

function TMacroRegistry.DefaultSectionOutput(const Name:string):Boolean;
var Index:Integer; Info:TMacroInfo;
begin
  Result:=False;
  if not FSections.Enabled or (Length(Name)<7) or (Copy(Name,1,3)<>'the') then Exit;
  Index:=SectionIndex(Copy(Name,4,MaxInt));
  if (Index<0) or ((Index=1) and not FSections.Chapters) then Exit;
  Info:=Find(Name);
  Result:=(Info=nil) or (Info.PackageSource<>'');
end;

function TMacroRegistry.SectionOutput(const Name:string):string;
begin Result:=ExpandSectionCounters('\'+Name,FSections,Self); end;

function TMacroRegistry.AdvanceSection(const Name:string; Starred:Boolean; Scopes:TList):Boolean;
var Index,Last,I,J:Integer; Scope:TMacroRegistry;
begin
  Index:=SectionIndex(Name);
  Result:=FSections.Enabled and ((Index<>1) or FSections.Chapters) and UsesStandardDefinition(Find(Name)) and
    StepSection(FSections,Index,Starred);
  if not Result then Exit;
  Last:=Index; if Index>0 then Last:=High(SectionNames);
  if Scopes<>nil then for I:=0 to Scopes.Count-1 do begin
    Scope:=TMacroRegistry(Scopes[I]);
    if (Scope<>nil) and (Scope<>Self) then for J:=Index to Last do Scope.FSections.Values[J]:=FSections.Values[J];
  end;
  for J:=Index to Last do ResetCounterChildren('c@'+SectionNames[J],Scopes);
end;

procedure TMacroRegistry.ApplySectionControl(const Name:string; Scopes:TList);
var I:Integer; Target:string; Scope:TMacroRegistry;
begin
  if not FSections.Enabled or not UsesStandardDefinition(Find(Name)) then Exit;
  if not ApplySectionCommand(FSections,'\'+Name) or (Name<>'appendix') then Exit;
  if Scopes<>nil then for I:=0 to Scopes.Count-1 do begin
    Scope:=TMacroRegistry(Scopes[I]);
    if (Scope<>nil) and (Scope<>Self) then ApplySectionCommand(Scope.FSections,'\appendix');
  end;
  Target:=SectionNames[2-Ord(FSections.Chapters)];
  ApplyDefinition('\gdef\the'+Target+'{\Alph{'+Target+'}}',Scopes);
end;

function TMacroRegistry.RegisterKey(const Name:string; Kind:PQuantityKind):string;
var Info:TMacroInfo; Value:Integer; LaTeXCounter:Boolean; Builtin:TQuantityKind; Metric:TLengthMetric;
begin
  Result:=''; LaTeXCounter:=(Length(Name)>2) and (Name[1]='c') and (Name[2]='@');
  Builtin:=qInteger;
  if (Kind<>nil) and (Length(Name)>=7) then begin
    if BoxMetric(Name,Metric) then Builtin:=qDimension
    else if LayoutMetric(Name,Metric) then Builtin:=MetricKind(Metric)
    else if MathSkipIndex(Name)>0 then Builtin:=qMathGlue;
  end;
  if not (FHasRegisters or LaTeXCounter or (Builtin<>qInteger)) then Exit;
  Info:=Find(Name);
  if Info<>nil then begin
    if Info.IsRegister and not Info.Undefined and ((Kind<>nil) or (Info.RegisterKind=qInteger)) then begin
      if Kind<>nil then Kind^:=Info.RegisterKind; Result:=Info.CounterRegister;
    end;
  end else if Builtin<>qInteger then begin Kind^:=Builtin; Result:=Name; end
  else if LaTeXCounter and IntegerValue(Name,Value) then Result:=Name;
end;

function TMacroRegistry.RegisterValue(const Name:string; out Value:Integer):Boolean;
begin Result:=IntegerValue(Name,Value) or (Copy(Name,1,1)='#'); end;

function TMacroRegistry.ReplacementBody(Info:TMacroInfo; const Modifier:string):string;
var Value:Integer;
begin
  if Info is TDelimiterMacro then Exit(TDelimiterMacro(Info).SizedBody(Modifier));
  if (Info.CounterRegister<>'') and IntegerValue(Info.CounterRegister,Value) then Exit(IntToStr(Value));
  Result:=Info.Body;
end;

function KernelRegister(Registry:TMacroRegistry; const Name:string; out Kind:TQuantityKind):Boolean;
var Value:Integer;
begin
  if Copy(Name,1,2)='c@' then begin
    Kind:=qInteger;
    Exit(Registry.IntegerValue(Name,Value) or ((DocumentCounterIndex(Copy(Name,3,MaxInt))>=0) and
      ((Name<>'c@framenumber') or Registry.FPresentation)));
  end;
  case Name of
    'linewidth','textwidth','columnwidth','textheight','paperheight','paperwidth',
    'columnsep','columnseprule','marginparwidth','marginparsep','marginparpush','oddsidemargin',
    'evensidemargin','topmargin','headheight','headsep','footskip','maxdimen','p@','z@':Kind:=qDimension;
    'smallskipamount','medskipamount','bigskipamount','floatsep','textfloatsep','intextsep',
    'dblfloatsep','dbltextfloatsep','topsep','partopsep','parsep','itemsep':Kind:=qGlue;
    else Exit(False);
  end;
  Result:=True;
end;

function TMacroRegistry.IsDefined(const Name:string):Boolean;
var Info:TMacroInfo; Value:Integer; Metric:TLengthMetric; Kind:TQuantityKind;
begin
  Info:=Find(Name);
  if Info<>nil then Exit(not Info.Undefined);
  if (Name='') or (Pos(' ',Name)>0) then Exit(False);
  Value:=SectionIndex(Name);
  if Value>=0 then Exit(FSections.Enabled and (Value<=FLastHeading) and ((Value<>1) or FSections.Chapters));
  if IsTextFormat(Name) or
    (Pos(' '+Name+' ',' '+CoreTextCommands+' '+MathStructures+' '+CommonMathFunctions+' ')>0) then Exit(True);
  if (ToolboxArity(Name)>0) or (Pos(' '+Name+' ',' '+ToolboxSwitches+' ')>0) then Exit(HasImport('etoolbox.sty'));
  if (KernelTestKind(Name)<>ktNone) or (MathSkipIndex(Name)>0) or LayoutMetric(Name,Metric) then Exit(True);
  if BoxMetric(Name,Metric) then case Metric of
    lmExtraRowHeight:Exit(HasImport('array.sty') or HasImport('tabularx.sty'));
    lmHeavyRuleWidth..lmBelowRuleSep:Exit(HasImport('booktabs.sty'));
    else Exit(True);
  end;
  case Name of
    'if','ifx','ifcat','ifnum','ifdim','ifodd','ifcase','iftrue','iffalse','ifdefined','ifcsname',
    'ifhmode','ifvmode','ifmmode','ifinner','ifvoid','ifhbox','ifvbox','ifeof','or','else','fi',
    'unless','relax','csname','endcsname','begingroup','endgroup','expandafter','noexpand',
    'unexpanded','detokenize','protected','long','def','gdef','xdef','edef','let','global',
    'the','number','romannumeral','advance','multiply','divide','count','dimen','skip','hbox','vbox',
    'newdimen','newlength','newskip','newmuskip','setlength','addtolength','muskip',
    'numexpr','dimexpr','glueexpr','muexpr','input','par','font','kern','hskip','vskip',
    'documentclass','newcommand','renewcommand','usepackage','begin','end':Result:=True;
    'ifthenelse','setboolean','newboolean','provideboolean','whiledo','boolean':Result:=HasImport('ifthen.sty');
    else if not EnginePrimitive(Name,FEngine,Result) then
      Result:=DefaultSectionOutput(Name) or KernelRegister(Self,Name,Kind) or IsCoreSymbol(Name);
  end;
end;

procedure TMacroRegistry.ResetCounterChildren(const Parent:string; Scopes:TList; Depth:Integer);
var I:Integer; Assignment:TTeXRegisterAssignment;
begin
  if (FCounterParents=nil) or (Depth>=32) then Exit;
  Assignment:=Default(TTeXRegisterAssignment); Assignment.Operation:=ioSet;
  Assignment.Operand:='0'; Assignment.Global:=True;
  for I:=0 to FCounterParents.Count-1 do if FCounterParents.ValueFromIndex[I]=Parent then begin
    Assignment.Name:=FCounterParents.Names[I]; ApplyRegister(Assignment,Scopes);
    ResetCounterChildren(Assignment.Name,Scopes,Depth+1);
  end;
end;

procedure TMacroRegistry.SaveRegister(const Key,Value:string);
begin
  if FRegisters=nil then begin FRegisters:=TStringList.Create; FRegisters.CaseSensitive:=True; end;
  if (FRegisters.Count>=4096) and (FRegisters.IndexOfName(Key)<0) then Exit;
  FRegisters.Values[Key]:=Value; DefinitionsChanged;
end;

procedure TMacroRegistry.ApplyRegister(const Assignment:TTeXRegisterAssignment; Scopes:TList);
var Previous,Operand,I,Index:Integer; Value:Int64; Key:string; Present:Boolean; Register:TMacroInfo;
  procedure Save(Scope:TMacroRegistry; const Name:string; Value:Integer);
  var Representation:string; Info:TMacroInfo; Index:Integer;
  begin
    if Scope=nil then Exit;
    Index:=Scope.SectionRegister(Name);
    if Index>=0 then begin
      if Index=Length(SectionNames) then Scope.FSections.NumberDepth:=Value else Scope.FSections.Values[Index]:=Value;
      Exit;
    end;
    Index:=Scope.DocumentRegister(Name);
    if Index>=0 then begin Scope.FDocumentCounters[Index]:=Value; Exit; end;
    Scope.SaveRegister(Name,IntToStr(Value));
    if Assignment.Operation=ioDeclare then begin
      if Assignment.Parent<>'' then begin
        if Scope.FCounterParents=nil then begin Scope.FCounterParents:=TStringList.Create; Scope.FCounterParents.CaseSensitive:=True; end;
        Scope.FCounterParents.Values[Name]:=Assignment.Parent;
      end;
      Representation:='the'+Copy(Name,3,MaxInt);
      if not Scope.IsDefined(Representation) then begin
        Info:=TMacroInfo.Create; Info.Name:=Representation; Info.CounterRegister:=Name; Info.Expandable:=True;
        Scope.Store(Info); Info.Release;
      end;
    end;
  end;
  procedure Publish(const Name:string; Value:Integer);
  var I:Integer;
  begin
    Save(Self,Name,Value);
    if Assignment.Global and (Scopes<>nil) then for I:=0 to Scopes.Count-1 do
      if TMacroRegistry(Scopes[I])<>Self then Save(TMacroRegistry(Scopes[I]),Name,Value);
  end;
  procedure ApplyLength;
  var Previous,Term:TTeXQuantity; P,I,Scale:Integer; Metric:TLengthMetric; Options:TLengthOptions;
    procedure SaveLength(Scope:TMacroRegistry);
    var Skip:Integer;
    begin
      if Assignment.Kind=qMathGlue then begin
        Skip:=MathSkipIndex(Assignment.Name);
        if Skip>0 then begin Scope.FLengths.MathSkips[Skip]:=Previous; Scope.DefinitionsChanged; Exit; end;
      end;
      if (Assignment.Kind=qDimension) and BoxMetric(Assignment.Name,Metric) then begin
        Scope.FLengths.Values[Metric]:=Previous.Value;
        Include(Scope.FLengths.Modified,Metric); Scope.DefinitionsChanged;
      end else begin
        if LayoutMetric(Assignment.Name,Metric) then begin
          Scope.FLengths.Values[Metric]:=Previous.Value;
          Include(Scope.FLengths.Known,Metric); Include(Scope.FLengths.Modified,Metric);
        end;
        Scope.SaveRegister(Assignment.Name,TeXQuantityText(Previous));
      end;
    end;
  begin
    if not LengthValue(Assignment.Name,Assignment.Kind,Previous) then Exit;
    if Assignment.Operation in [ioMultiply,ioDivide] then begin
      if not ResolveIntegerOperand(Assignment.Operand,Self,Scale) then Exit;
      if Assignment.Operation=ioMultiply then begin
        if not ScaleQuantity(Previous,Scale,1) then Exit;
      end else if not ScaleQuantity(Previous,1,Scale,True) then Exit;
    end else begin
      P:=1; Options:=[];
      if ((Assignment.Command='setlength') or (Assignment.Command='addtolength')) and HasImport('calc.sty') then
        Include(Options,loExpression);
      if not ReadTeXQuantity(Assignment.Operand,P,FLengths,Assignment.Kind,Term,Options) then Exit;
      SkipTeXSpace(Assignment.Operand,P); if P<=Length(Assignment.Operand) then Exit;
      if Assignment.Operation=ioSet then Previous:=Term
      else if not AddQuantity(Previous,Term,1) then Exit;
    end;
    SaveLength(Self);
    if Assignment.Global and (Scopes<>nil) then for I:=0 to Scopes.Count-1 do
      if (Scopes[I]<>nil) and (TMacroRegistry(Scopes[I])<>Self) then
        SaveLength(TMacroRegistry(Scopes[I]));
  end;
begin
  if Assignment.Operation in [ioAllocate,ioBind] then begin
    if Assignment.Operation=ioAllocate then begin Inc(CountAllocation); Key:='#alloc:'+IntToStr(CountAllocation); end
    else begin
      if not ResolveIntegerOperand(Assignment.Operand,Self,Operand) or (Operand<0) or (Operand>32767) then Exit;
      case Assignment.Kind of
        qDimension:Key:='#dimen';
        qGlue:Key:='#skip';
        qMathGlue:Key:='#muskip';
        else Key:='#';
      end;
      Key:=Key+IntToStr(Operand);
    end;
    Register:=TMacroInfo.Create;
    try
      Register.Name:=Assignment.Name; Register.CounterRegister:=Key; Register.IsRegister:=True; Register.RegisterKind:=Assignment.Kind;
      Store(Register);
      if Assignment.Global and (Scopes<>nil) then for I:=0 to Scopes.Count-1 do
        if TMacroRegistry(Scopes[I])<>Self then TMacroRegistry(Scopes[I]).Store(Register);
    finally Register.Release; end;
    Exit;
  end;
  if Assignment.Kind<>qInteger then begin ApplyLength; Exit; end;
  Present:=RegisterValue(Assignment.Name,Previous);
  if Assignment.Operation=ioDeclare then begin
    if not Present then Publish(Assignment.Name,0);
    Exit;
  end;
  if not Present then Exit;
  if Assignment.Operation=ioStep then Operand:=1
  else if not ResolveIntegerOperand(Assignment.Operand,Self,Operand) then Exit;
  case Assignment.Operation of
    ioSet:Value:=Operand;
    ioAdd,ioStep:Value:=Int64(Previous)+Operand;
    ioMultiply:Value:=Int64(Previous)*Operand;
    ioDivide:if Operand<>0 then Value:=Int64(Previous) div Operand else Exit;
    else Exit;
  end;
  if (Value<-High(Integer)) or (Value>High(Integer)) then Exit;
  Publish(Assignment.Name,Integer(Value));
  if Assignment.Operation=ioStep then begin
    ResetCounterChildren(Assignment.Name,Scopes);
    Index:=SectionRegister(Assignment.Name);
    if Index in [1..High(SectionNames)] then for I:=Index+1 to High(SectionNames) do begin
      Key:='c@'+SectionNames[I]; Publish(Key,0); ResetCounterChildren(Key,Scopes);
    end;
  end;
end;
