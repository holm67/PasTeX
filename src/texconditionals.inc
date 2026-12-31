{ SPDX-License-Identifier: GPL-3.0-or-later }
type TEngineFamily=(efOther,efPdf,efXe,efLua);

function EngineFamily(const Engine:string):TEngineFamily;
begin
  case LowerCase(ChangeFileExt(ExtractFileName(Engine),'')) of
    '','pdflatex','pdftex':Result:=efPdf;
    'xelatex','xetex':Result:=efXe;
    'lualatex','luatex','luahbtex':Result:=efLua;
    else Result:=efOther;
  end;
end;

function EngineConditional(const Command,Engine:string; out Value:Boolean):Boolean;
begin
  if (Length(Command)<3) or not (Command[1] in ['i','I']) or not (Command[2] in ['f','F']) then Exit(False);
  Result:=True;
  case LowerCase(Command) of
    'ifxetex':Value:=EngineFamily(Engine)=efXe;
    'ifluatex':Value:=EngineFamily(Engine)=efLua;
    'ifpdftex':Value:=EngineFamily(Engine)=efPdf;
    'iftutex':Value:=EngineFamily(Engine) in [efXe,efLua];
    'ifpdf':Value:=EngineFamily(Engine) in [efPdf,efLua];
    'ifetex','iftrue':Value:=True;
    'iffalse':Value:=False;
    else begin Value:=False; Result:=False; end;
  end;
end;

function EnginePrimitive(const Name,Engine:string; out Present:Boolean):Boolean;
begin
  Result:=True;
  case Name of
    'XeTeXversion','XeTeXrevision','XeTeXinterchartoks','XeTeXfonttype':Present:=EngineFamily(Engine)=efXe;
    'luatexversion','luatexrevision','directlua','latelua','outputmode','pdfextension','pdfvariable':
      Present:=EngineFamily(Engine)=efLua;
    'pdfoutput','pdftexversion','pdftexrevision':Present:=EngineFamily(Engine)=efPdf;
    'pdfstrcmp':Present:=EngineFamily(Engine) in [efPdf,efXe];
    else Result:=False;
  end;
end;

function ExpandControlName(var Name:string; Registry:TMacroRegistry):Boolean;
var Expanded:string;
begin
  { A structural scan only needs the spelling. An active test expands the
    character tokens before lookup, without defining an absent command. }
  if (Registry=nil) or ((Pos('\',Name)=0) and (Pos('%',Name)=0)) then Exit(True);
  if Registry.FOperandDepth>=16 then Exit(False);
  Inc(Registry.FOperandDepth);
  try
    Result:=Registry.ExpandDefinitionBody(Name,Expanded) and (Pos('\',Expanded)=0);
    if Result then Name:=Expanded;
  finally Dec(Registry.FOperandDepth); end;
end;
function ReadIndirectName(const Source,Command:string; var Position:Integer;
  Registry:TMacroRegistry; out Name:string):Boolean;
var P,A,First,Depth:Integer; Token:string; Closed:Boolean;
begin
  Result:=False; P:=Position; SkipTeXSpace(Source,P);
  if (Command='@namedef') or (Command='@nameuse') then begin
    Name:=ReadTeXGroup(Source,P,'{','}',False,@Closed);
    if not Closed then Exit;
  end else begin
    First:=P; Depth:=1;
    while (P<=Length(Source)) and (P-First<=65536) do begin
      if Source[P]='%' then begin SkipTeXSpace(Source,P); Continue; end;
      if Source[P]<>'\' then begin Inc(P); Continue; end;
      A:=P; Token:=ReadTeXCommand(Source,P);
      if Token='endcsname' then begin
        Dec(Depth); if Depth=0 then Break;
      end else if (Token='csname') or (Token='ifcsname') then begin
        Inc(Depth); if Depth>32 then Exit;
      end;
    end;
    if Depth<>0 then Exit;
    Name:=Copy(Source,First,A-First);
  end;
  if not ExpandControlName(Name,Registry) then Exit;
  Position:=P; Result:=True;
end;

type
  TTeXConditionalParts=record
    Count:Integer;
    Branches:array of record First,After:Integer; end;
  end;
  PTeXConditionalParts=^TTeXConditionalParts;

function ReadIntegerOperand(const Source:string; var P:Integer; AllowName:Boolean; Depth:Integer=0):Boolean; forward;

const TogglePrefix='etb@tgl@';

function ToolboxArity(const Name:string):Integer;
var I:Integer;
begin
  if (Length(Name)>=5) and (Name[1] in ['i','n']) and (Pos(' ',Name)=0) then
    for I:=Low(ToolboxTests) to High(ToolboxTests) do
      if Pos(' '+Name+' ',' '+ToolboxTests[I]+' ')>0 then Exit(I);
  Result:=0;
end;

function ReadSwitch(const Source:string; var Position:Integer; Registry:TMacroRegistry;
  out Name,State:string; out Global:Boolean):Boolean;
var P:Integer; Command,Base:string; Setter:TMacroInfo; Closed,Toggle:Boolean;
begin
  Result:=False;
  if (Position<1) or (Position>=Length(Source)) or (Source[Position]<>'\') then Exit;
  if (Registry<>nil) and not Registry.FHasSwitches and not (Source[Position+1] in ['n','p','g']) then Exit;
  State:=''; P:=Position; Command:=ReadTeXCommand(Source,P); Global:=Command='global';
  if Global then begin SkipTeXSpace(Source,P); Command:=ReadTeXCommand(Source,P); end;
  case Command of
    'newif':begin
      SkipTeXSpace(Source,P); Name:=ReadTeXCommand(Source,P);
      if (Length(Name)<=2) or (Copy(Name,1,2)<>'if') then Exit;
    end;
    'newboolean','provideboolean','setboolean','newbool','providebool','setbool','booltrue','boolfalse',
    'newtoggle','providetoggle','settoggle','toggletrue','togglefalse':begin
      if Registry<>nil then begin
        if not UsesStandardDefinition(Registry.Find(Command)) then Exit;
        if EndsStr('boolean',Command) then begin
          if not Registry.HasImport('ifthen.sty') then Exit;
        end else if not Registry.HasImport('etoolbox.sty') then Exit;
      end;
      Base:=Trim(ReadTeXGroup(Source,P,'{','}',False,@Closed));
      if not Closed or (Base='') or (Pos('\',Base)>0) then Exit;
      Toggle:=Pos('toggle',Command)>0;
      if Toggle then Name:=TogglePrefix+Base else Name:='if'+Base;
      if Command[1] in ['n','p'] then begin
        if (Registry<>nil) and (Registry.Find(Name)<>nil) then State:='keep'
        else if Toggle then State:='\iffalse';
      end else begin
        if Command[1]='s' then begin
          State:=Trim(ReadTeXGroup(Source,P,'{','}',False,@Closed));
          if Command='setboolean' then State:=LowerCase(State);
          if not Closed or ((State<>'true') and (State<>'false')) then Exit;
        end else if EndsStr('true',Command) then State:='true' else State:='false';
        if Registry<>nil then begin
          Setter:=Registry.Find(Name);
          if (Setter=nil) or (Setter.PreviewAdapter<>'condition') then Exit;
        end;
        State:='\if'+State;
      end;
    end;
    else begin
      if (Length(Command)<5) or (Command='iftrue') or (Command='iffalse') or
        not (EndsStr('true',Command) or EndsStr('false',Command)) then Exit;
      if Registry<>nil then begin
        Setter:=Registry.Find(Command);
        if (Setter=nil) or (Setter.PreviewAdapter<>'switch') then Exit;
        Name:=Setter.PreviewName; State:=Setter.Body;
      end;
    end;
  end;
  Position:=P; Result:=True;
end;

function ReadTeXSwitch(const Source:string; var Position:Integer; Registry:TMacroRegistry):Boolean;
var Name,State:string; Global:Boolean;
begin Result:=ReadSwitch(Source,Position,Registry,Name,State,Global); end;

function TMacroRegistry.ApplySwitch(const Source:string; var Position:Integer; Scopes:TList):Boolean;
var Name,Base,State:string; Global:Boolean;
  procedure Define(const Command,Kind,Body:string);
  var Info:TMacroInfo; I:Integer;
  begin
    Info:=TMacroInfo.Create;
    try
      Info.Name:=Command; Info.PreviewAdapter:=Kind; Info.PreviewName:=Name; Info.Body:=Body;
      Store(Info);
      if Global and (Scopes<>nil) then
        for I:=0 to Scopes.Count-1 do TMacroRegistry(Scopes[I]).Store(Info);
    finally Info.Release; end;
  end;
begin
  Result:=ReadSwitch(Source,Position,Self,Name,State,Global);
  if not Result or (State='keep') then Exit;
  if State='' then begin
    Base:=Copy(Name,3,MaxInt);
    Define(Base+'true','switch','\iftrue'); Define(Base+'false','switch','\iffalse');
    State:='\iffalse';
  end;
  Define(Name,'condition',State);
end;

function SwitchValue(const Command:string; Registry:TMacroRegistry; out Value:Boolean):Boolean;
var Info:TMacroInfo;
begin
  Result:=False;
  if (Length(Command)<3) or (Copy(Command,1,2)<>'if') then Exit;
  Value:=False;
  if Registry=nil then
    Exit((Length(Command)>3) and (Command<>'ifthenelse') and (ToolboxArity(Command)=0));
  if not Registry.FHasSwitches then Exit;
  Info:=Registry.Find(Command);
  Result:=(Info<>nil) and (Info.PreviewAdapter='condition');
  if Result then Value:=Info.Body='\iftrue';
end;

function ResolveIntegerOperand(const Operand:string; Registry:TMacroRegistry; out Number:Integer):Boolean;
var Expanded:string; Value:Int64;
begin
  if not TryStrToInt64(Trim(Operand),Value) then begin
    if (Registry=nil) or (Registry.FOperandDepth>=16) then Exit(False);
    Inc(Registry.FOperandDepth);
    try
      if not Registry.ExpandDefinitionBody('\number '+Operand,Expanded) or
        not TryStrToInt64(Trim(Expanded),Value) then Exit(False);
    finally Dec(Registry.FOperandDepth); end;
  end;
  Result:=(Value>=-High(Integer)) and (Value<=High(Integer));
  if Result then Number:=Value;
end;

function ReadTestInteger(const Source:string; var P:Integer; Registry:TMacroRegistry;
  Project:Boolean; out Number:Integer):Boolean;
var Start:Integer;
begin
  Start:=P; Number:=0;
  Result:=ReadIntegerOperand(Source,P,True) and
    (Project or ResolveIntegerOperand(Copy(Source,Start,P-Start),Registry,Number));
end;

function ReadRelation(const S:string; var P:Integer; Registry:TMacroRegistry;
  Dimensions,Project:Boolean; out Value:Boolean):Boolean;
var Left,Right:Integer; Relation:Char;
  function Operand(out Number:Integer):Boolean;
  var Quantity:TTeXQuantity;
  begin
    if not Dimensions then Exit(ReadTestInteger(S,P,Registry,Project,Number));
    if Project then Result:=ReadTeXQuantity(S,P,FontLengths(10),qDimension,Quantity,[loProjection])
    else if Registry<>nil then Result:=ReadTeXQuantity(S,P,Registry.FLengths,qDimension,Quantity)
    else Result:=ReadTeXQuantity(S,P,Default(TLengthContext),qDimension,Quantity);
    if Result then Number:=Quantity.Value;
  end;
begin
  Result:=False;
  if not Operand(Left) then Exit;
  SkipTeXSpace(S,P);
  if (P>Length(S)) or not (S[P] in ['<','=','>']) then Exit;
  Relation:=S[P]; Inc(P);
  if not Operand(Right) then Exit;
  case Relation of
    '<':Value:=Left<Right;
    '=':Value:=Left=Right;
    '>':Value:=Left>Right;
  end;
  Result:=True;
end;

function ModeTest(const Key:string; Mode:TTeXConditionalMode):Boolean;
begin
  case Key of
    'hmode':Result:=Mode in [cmText,cmRestrictedText];
    'vmode':Result:=Mode in [cmVertical,cmInternalVertical];
    'mmode':Result:=Mode in [cmMath,cmDisplayMath];
    else Result:=Mode in [cmInternalVertical,cmRestrictedText,cmMath];
  end;
end;

function FlagValue(const Key:string; Registry:TMacroRegistry; Mode:TTeXConditionalMode; out Truth:Boolean):Boolean;
begin
  Result:=True;
  case Key of
    'hmode','vmode','mmode','inner':begin Truth:=ModeTest(Key,Mode); Result:=Mode<>cmUnspecified; end;
    '@twocolumn':Truth:=TeXListContains(Registry.FClassOptions,'twocolumn');
    '@twoside':Truth:=TeXListContains(Registry.FClassOptions,'twoside') or
      (Registry.HasImport('book.cls') and not TeXListContains(Registry.FClassOptions,'oneside'));
    else Result:=EngineConditional('if'+Key,Registry.Engine,Truth) or SwitchValue('if'+Key,Registry,Truth);
  end;
end;

function IfThenValue(const Test:string; Registry:TMacroRegistry; Mode:TTeXConditionalMode;
  out Value:Boolean):Boolean;
var P:Integer;
  function Expression(Depth:Integer; Evaluate:Boolean; out Truth:Boolean):Boolean;
  var Cmd,Arg,Other,Left,Right:string; Q,N:Integer; Negate,Active,Term,Closed:Boolean;
  begin
    Result:=False; Truth:=False; Active:=Evaluate;
    if Depth>=32 then Exit;
    repeat
      Negate:=False; Term:=False;
      repeat
        SkipTeXSpace(Test,P); Q:=P; Cmd:=ReadTeXCommand(Test,Q);
        if (Cmd<>'not') and (Cmd<>'NOT') then Break;
        P:=Q; Negate:=not Negate;
      until False;
      case Cmd of
        '(':begin
          P:=Q; if not Expression(Depth+1,Active,Term) then Exit;
        end;
        'boolean','equal','lengthtest','isodd','isundefined':begin
          P:=Q; Arg:=ReadTeXGroup(Test,P,'{','}',False,@Closed); if not Closed then Exit;
          if Cmd='equal' then begin
            Other:=ReadTeXGroup(Test,P,'{','}',False,@Closed); if not Closed then Exit;
          end;
          if Active then begin
            Q:=1;
            case Cmd of
              'boolean':if not FlagValue(Trim(Arg),Registry,Mode,Term) then Exit;
              'equal':begin
                if not Registry.ExpandDefinitionBody(Arg,Left) or
                   not Registry.ExpandDefinitionBody(Other,Right) then Exit;
                Term:=Left=Right;
              end;
              else begin
                case Cmd of
                  'lengthtest':if not ReadRelation(Arg,Q,Registry,True,False,Term) then Exit;
                  'isodd':begin
                    if not ReadTestInteger(Arg,Q,Registry,False,N) then Exit;
                    Term:=Odd(N);
                  end;
                  'isundefined':begin
                    SkipTeXSpace(Arg,Q); Left:=ReadTeXCommand(Arg,Q); if Left='' then Exit;
                    Term:=not Registry.IsDefined(Left);
                  end;
                end;
                SkipTeXSpace(Arg,Q); if Q<=Length(Arg) then Exit;
              end;
            end;
          end;
        end;
        else if not ReadRelation(Test,P,Registry,False,not Active,Term) then Exit;
      end;
      { ifthen combines adjacent tests left to right and skips inactive terms. }
      if Active then Truth:=Term xor Negate;
      SkipTeXSpace(Test,P); if P>Length(Test) then Exit(Depth=0);
      Cmd:=ReadTeXCommand(Test,P);
      case Cmd of
        ')':Exit(Depth>0);
        'AND','and':Active:=Evaluate and Truth;
        'OR','or':Active:=Evaluate and not Truth;
        else Exit;
      end;
    until False;
  end;
begin
  if (Registry.FOperandDepth>=16) or (Length(Test)>65536) then Exit(False);
  P:=1; Inc(Registry.FOperandDepth);
  try Result:=Expression(0,True,Value); finally Dec(Registry.FOperandDepth); end;
end;

function ConditionalToken(const S:string; var At:Integer):string;
var Start:Integer;
begin
  if At>Length(S) then Exit('');
  Start:=At;
  if S[At]='\' then begin
    ReadTeXCommand(S,At); Result:=Copy(S,Start,At-Start);
    if (Length(Result)>1) and (Result[2] in ['a'..'z','A'..'Z','@']) then SkipTeXSpace(S,At);
  end else begin
    Inc(At);
    while (At<=Length(S)) and (Byte(S[At]) and $C0=$80) do Inc(At);
    Result:=Copy(S,Start,At-Start);
  end;
end;

function TokenCategory(const Token:string):Integer;
begin
  case Token[1] of
    '\':Result:=0;
    '{':Result:=1;
    '}':Result:=2;
    '$':Result:=3;
    '&':Result:=4;
    '#':Result:=6;
    '^':Result:=7;
    '_':Result:=8;
    ' ',#9,#10,#13:Result:=10;
    'a'..'z','A'..'Z',#128..#255:Result:=11;
    '~':Result:=13;
    else Result:=12;
  end;
end;

function SameMeaning(const Left,Right:string; Registry:TMacroRegistry):Boolean;
var L,R:TMacroInfo; A,B:string;
begin
  if Left=Right then Exit(True);
  if (Left[1]<>'\') or (Right[1]<>'\') or (Registry=nil) then Exit(False);
  A:=Copy(Left,2,MaxInt); B:=Copy(Right,2,MaxInt);
  L:=Registry.Find(A); R:=Registry.Find(B);
  if (L=nil) or (R=nil) or L.Undefined or R.Undefined then
    Exit(not Registry.IsDefined(A) and not Registry.IsDefined(B));
  Result:=(L=R) or ((L.NativeName<>'') and (L.NativeName=R.NativeName)) or
    (L.Expandable and R.Expandable and (L.Signature=R.Signature) and (L.ArgCount=R.ArgCount) and
     (L.OptionalFirst=R.OptionalFirst) and (L.DefaultArgument=R.DefaultArgument) and
     (L.ProtectExpansion=R.ProtectExpansion) and (L.Body=R.Body));
end;

{$I etoolbox.inc}

type TKernelTest=(ktNone,ktPackage,ktClass,ktPackageOptions,ktClassOptions,ktUndefined,
  ktNoValue,ktValue,ktBlank,ktBoolean,ktToolbox);
function KernelTestKind(const Name:string):TKernelTest;
begin
  case Name of
    'IfPackageLoadedTF','IfPackageLoadedT','IfPackageLoadedF','@ifpackageloaded':Result:=ktPackage;
    'IfClassLoadedTF','IfClassLoadedT','IfClassLoadedF','@ifclassloaded':Result:=ktClass;
    'IfPackageLoadedWithOptionsTF','IfPackageLoadedWithOptionsT','IfPackageLoadedWithOptionsF',
    '@ifpackagewith':Result:=ktPackageOptions;
    'IfClassLoadedWithOptionsTF','IfClassLoadedWithOptionsT','IfClassLoadedWithOptionsF',
    '@ifclasswith':Result:=ktClassOptions;
    '@ifundefined':Result:=ktUndefined;
    'IfNoValueT','IfNoValueF','IfNoValueTF':Result:=ktNoValue;
    'IfValueT','IfValueF','IfValueTF':Result:=ktValue;
    'IfBlankT','IfBlankF','IfBlankTF':Result:=ktBlank;
    'IfBooleanT','IfBooleanF','IfBooleanTF':Result:=ktBoolean;
    else if ToolboxArity(Name)>0 then Result:=ktToolbox else Result:=ktNone;
  end;
end;

function TestArguments(Kind:TKernelTest; const Command:string):Integer;
begin
  if Kind=ktToolbox then Exit(ToolboxArity(Command));
  if Kind in [ktPackageOptions,ktClassOptions] then Exit(2);
  if (Kind=ktNone) and (Command<>'ifthenelse') then Exit(0);
  Result:=1;
end;

{ The editor substitutes real parameter values in predicates and retains
  source bindings in the branches. The positions refer to the template. }
function ConditionalTestEnd(const S,Command:string; Start:Integer):Integer;
var P,I,Count:Integer; Dummy:Boolean;
  procedure Token;
  begin
    if (P<Length(S)) and (S[P]='#') and (S[P+1] in ['1'..'9']) then Inc(P,2)
    else ConditionalToken(S,P);
  end;
begin
  Result:=Start; P:=Start; SkipTeXSpace(S,P);
  case Command of
    'ifnum','ifdim':if not ReadRelation(S,P,nil,Command='ifdim',True,Dummy) then Exit;
    'ifodd','ifcase':if not ReadIntegerOperand(S,P,True) then Exit;
    'if','ifx','ifcat':begin Token; Token; end;
    'ifdefined':Token;
    'ifcsname':begin P:=PosEx('\endcsname',S,P); if P=0 then Exit; end;
    else begin
      Count:=TestArguments(KernelTestKind(Command),Command);
      if Count=0 then Exit;
      for I:=1 to Count do begin
        SkipTeXSpace(S,P);
        if Copy(S,P,1)='{' then ReadTeXGroup(S,P,'{','}') else Token;
      end;
    end;
  end;
  Result:=P;
end;

function ReadTeXConditional(const Source,Engine:string; var Position:Integer; out First,After:Integer;
  Registry:TMacroRegistry; Parts:PTeXConditionalParts; Mode:TTeXConditionalMode; Unclosed:PUnclosedTests;
  const ShortVerbs:TSysCharSet=[]):Boolean;
var P,A,Depth,Branch,BranchFirst,Selector,L:Integer;
    Command,Name,Left,Right:string; Value,Invert,Dummy,Cases,InElse,Selected:Boolean;
    Stack:TUnclosedTests;
  function AlreadyOpen(At:Integer):Boolean;
  var Lo,Hi,Mid:Integer;
  begin
    Lo:=0; Hi:=High(Unclosed^);
    while Lo<=Hi do begin
      Mid:=Lo+(Hi-Lo) div 2;
      if Unclosed^[Mid]=At then Exit(True);
      if Unclosed^[Mid]<At then Lo:=Mid+1 else Hi:=Mid-1;
    end;
    Result:=False;
  end;
  procedure Push;
  begin
    if Unclosed<>nil then begin
      if Depth>Length(Stack) then SetLength(Stack,Depth*2+4);
      Stack[Depth-1]:=A;
    end;
    Inc(Depth);
  end;
  function ExpandToken(var Token:string):Boolean;
  var I,At:Integer; M:TMacroInfo; Body:string;
  begin
    Result:=True;
    for I:=0 to 15 do begin
      if Token[1]<>'\' then Exit;
      if Registry=nil then Exit(False);
      M:=Registry.Find(Copy(Token,2,MaxInt));
      if (M=nil) or M.Undefined or not M.Expandable then Exit;
      if M.ArgCount<>0 then Exit(False);
      Body:=Trim(M.Body); At:=1; Token:=ConditionalToken(Body,At);
      if (Token='') or (At<=Length(Body)) then Exit(False);
    end;
    Result:=False;
  end;
  procedure SkipControlSpace(var At:Integer);
  var Start,Lines:Integer;
  begin
    Start:=At; Lines:=0;
    while (At<=Length(Source)) and (Source[At] in [' ',#9,#10,#13]) do begin
      if Source[At]=#10 then Inc(Lines);
      Inc(At);
    end;
    if Lines>1 then At:=Start;
  end;
  procedure FinishBranch;
  begin
    if Parts<>nil then begin
      if Parts^.Count=Length(Parts^.Branches) then SetLength(Parts^.Branches,2*Parts^.Count+2);
      Parts^.Branches[Parts^.Count].First:=BranchFirst;
      Parts^.Branches[Parts^.Count].After:=A; Inc(Parts^.Count);
    end;
    if not Selected and (InElse or (Selector=Branch)) then begin
      First:=BranchFirst; After:=A; Selected:=True;
    end;
    Inc(Branch);
  end;
  function GroupTest:Boolean;
  var Kind:TKernelTest; Key:string; Args:TTestArguments; I,Count:Integer; Closed,Yes,No:Boolean;
    function ReadBranch(Index:Integer):Boolean;
    begin
      SkipTeXSpace(Source,P); BranchFirst:=P+1;
      ReadTeXGroup(Source,P,'{','}',False,@Closed);
      Result:=Closed;
      if Closed then begin A:=P-1; Branch:=Index; FinishBranch; end;
    end;
  begin
    Result:=False;
    Kind:=KernelTestKind(Command); Count:=TestArguments(Kind,Command);
    if Count=0 then Exit;
    if (Parts=nil) and (Registry=nil) and ((Kind<ktNoValue) or (Kind=ktToolbox)) then Exit;
    if (Registry<>nil) and not UsesStandardDefinition(Registry.Find(Command)) then Exit;
    for I:=1 to Count do begin
      SkipTeXSpace(Source,P); if P>Length(Source) then Exit;
      if (Kind>=ktNoValue) and not (Source[P] in ['{','}']) then Args[I]:=ReadTeXArgument(Source,P)
      else begin
        Args[I]:=ReadTeXGroup(Source,P,'{','}',False,@Closed);
        if not Closed then Exit;
      end;
    end;
    Key:=Trim(Args[1]);
    if (Kind in [ktPackage..ktClassOptions]) and (Pos('\',Key)>0) then Exit;
    if (Kind=ktUndefined) and not ExpandControlName(Key,Registry) then Exit;
    Value:=False;
    if Parts=nil then case Kind of
      ktNone:if not Registry.HasImport('ifthen.sty') or not IfThenValue(Key,Registry,Mode,Value) then Exit;
      ktPackage:Value:=Registry.HasImport(Key+'.sty');
      ktClass:Value:=Registry.HasImport(Key+'.cls');
      ktPackageOptions:Value:=Registry.HasOptions(Key+'.sty',Args[2]);
      ktClassOptions:Value:=Registry.HasOptions(Key+'.cls',Args[2]);
      ktUndefined:Value:=not Registry.IsDefined(Key);
      ktNoValue:Value:=Key='\NoValue';
      ktValue:Value:=Key<>'\NoValue';
      ktBlank:Value:=Key='';
      ktToolbox:begin
        if (Registry.FOperandDepth>=16) or not Registry.HasImport('etoolbox.sty') then Exit;
        Inc(Registry.FOperandDepth);
        try
          if not ToolboxValue(Command,Args,Registry,Mode,Value) then Exit;
        finally Dec(Registry.FOperandDepth); end;
      end;
      ktBoolean:begin
        if (Key<>'\BooleanTrue') and (Key<>'\BooleanFalse') then Exit;
        Value:=Key='\BooleanTrue';
      end;
    end;
    Selector:=Ord(not Value); InElse:=False; Selected:=False;
    if Parts<>nil then Parts^.Count:=0;
    Yes:=(Kind in [ktNone,ktToolbox]) or (Command[1]='@') or (Pos('T',Command)>0);
    No:=(Kind in [ktNone,ktToolbox]) or (Command[1]='@') or (Command[Length(Command)]='F');
    if Yes and not ReadBranch(0) then Exit;
    if No and not ReadBranch(1) then Exit;
    if not Selected then begin First:=P; After:=P; end;
    Position:=P; Result:=True;
  end;
begin
  Result:=False; First:=Position; After:=Position; P:=Position;
  if (P<1) or (P+2>Length(Source)) or (Source[P]<>'\') then Exit;
  if ((Source[P+1]='n') and (Source[P+2]='o')) or ((Source[P+1]='I') and (Source[P+2]='f')) or
     ((Source[P+1]='@') and (Source[P+2]='i')) then begin
    Command:=ReadTeXCommand(Source,P); Exit(GroupTest);
  end;
  if not (((Source[P+1]='i') and (Source[P+2]='f')) or
          ((Source[P+1]='u') and (Copy(Source,P,7)='\unless'))) then Exit;
  if (Unclosed<>nil) and AlreadyOpen(P) then Exit;
  Command:=ReadTeXCommand(Source,P); Invert:=Command='unless';
  if (Command='ifthenelse') or (ToolboxArity(Command)>0) then Exit(GroupTest);
  if Invert then begin
    SkipTeXSpace(Source,P);
    if (Unclosed<>nil) and AlreadyOpen(P) then Exit;
    Command:=ReadTeXCommand(Source,P);
  end;
  Cases:=Command='ifcase';
  if not EngineConditional(Command,Engine,Value) then begin
    case Command of
      'ifdefined','ifcsname':begin
        if Command='ifcsname' then begin
          if not ReadIndirectName(Source,Command,P,Registry,Name) then Exit;
        end else begin
          SkipTeXSpace(Source,P); Name:=ReadTeXCommand(Source,P); if Name='' then Exit;
        end;
        if Registry<>nil then Value:=Registry.IsDefined(Name)
        else if (Parts=nil) and not EnginePrimitive(Name,Engine,Value) then Exit;
      end;
      'if','ifcat','ifx':begin
        SkipTeXSpace(Source,P); Left:=ConditionalToken(Source,P); Right:=ConditionalToken(Source,P);
        if (Left='') or (Right='') then Exit;
        if Parts=nil then begin
          if Command='ifx' then begin
            if (Registry=nil) and (Left[1]='\') and (Right[1]='\') then Exit;
            Value:=SameMeaning(Left,Right,Registry);
          end else begin
            if not ExpandToken(Left) or not ExpandToken(Right) then Exit;
            if Command='ifcat' then Value:=TokenCategory(Left)=TokenCategory(Right)
            else Value:=(Left=Right) or ((Left[1]='\') and (Right[1]='\'));
          end;
        end;
      end;
      'ifhmode','ifvmode','ifmmode','ifinner':begin
        if (Parts=nil) and (Mode=cmUnspecified) then Exit;
        Value:=ModeTest(Copy(Command,3,MaxInt),Mode);
      end;
      'ifnum','ifdim':if not ReadRelation(Source,P,Registry,Command='ifdim',Parts<>nil,Value) then Exit;
      'ifodd':begin if not ReadTestInteger(Source,P,Registry,Parts<>nil,L) then Exit; Value:=Odd(L); end;
      'ifcase':if Invert or not ReadTestInteger(Source,P,Registry,Parts<>nil,Selector) then Exit;
      else if ((Registry=nil) and (Parts=nil)) or not SwitchValue(Command,Registry,Value) then Exit;
    end;
  end;
  if not Cases then Selector:=Ord(Value=Invert);
  SkipControlSpace(P);
  if Parts<>nil then Parts^.Count:=0;
  BranchFirst:=P; Branch:=0; InElse:=False; Selected:=False; Depth:=1;
  while NextTeXCommand(Source,P,Command,@A,ShortVerbs) do begin
    case Command of
      'if','ifx','ifcat','ifdefined':begin
        Push; SkipTeXSpace(Source,P); ConditionalToken(Source,P);
        if Command<>'ifdefined' then ConditionalToken(Source,P);
      end;
      'ifnum','ifdim','ifodd','ifcase','ifcsname','ifhmode','ifvmode','ifmmode',
      'ifinner','ifeof','ifvoid','ifhbox','ifvbox':Push;
      'fi':begin
        Dec(Depth);
        if Depth=0 then begin
          FinishBranch;
          if not Selected then begin First:=A; After:=A; end;
          SkipControlSpace(P); Position:=P; Exit(True);
        end;
      end;
      'else','or':if (Depth=1) and not InElse and (Cases or (Command='else')) then begin
        FinishBranch; InElse:=Command='else';
        SkipControlSpace(P); BranchFirst:=P;
      end;
      else if EngineConditional(Command,Engine,Dummy) or SwitchValue(Command,Registry,Dummy) then Push;
    end;
  end;
  { A missing \fi leaves the still-open nested tests on the stack. Reuse
    their offsets while the caller recovers, including any balanced siblings. }
  if (Unclosed<>nil) and (Depth>1) then begin
    SetLength(Stack,Depth-1); Unclosed^:=Stack;
  end;
end;

function ReadEngineConditional(const Source,Engine:string; var Position:Integer; out First,After:Integer;
  Registry:TMacroRegistry; Mode:TTeXConditionalMode; Unclosed:PUnclosedTests):Boolean;
begin
  if Registry<>nil then
    Result:=ReadTeXConditional(Source,Engine,Position,First,After,Registry,nil,Mode,Unclosed,Registry.ShortVerbs)
  else Result:=ReadTeXConditional(Source,Engine,Position,First,After,nil,nil,Mode,Unclosed);
end;

function SkipTeXConditional(const Source:string; var Position:Integer; Unclosed:PUnclosedTests;
  const ShortVerbs:TSysCharSet):Boolean;
var Parts:TTeXConditionalParts; A,B:Integer;
begin Result:=ReadTeXConditional(Source,'',Position,A,B,nil,@Parts,cmUnspecified,Unclosed,ShortVerbs); end;

procedure BlankTeX(var Source:string; First,After:Integer);
var I:Integer;
begin
  for I:=First to After-1 do if not (Source[I] in [#10,#13]) then Source[I]:=' ';
end;

function SelectTeXBranch(var Source:string; var Position:Integer; Registry:TMacroRegistry;
  Mode:TTeXConditionalMode; Unclosed:PUnclosedTests):Boolean;
var P,A,B:Integer;
begin
  P:=Position;
  Result:=ReadEngineConditional(Source,Registry.Engine,P,A,B,Registry,Mode,Unclosed);
  if not Result then Exit;
  BlankTeX(Source,Position,A); BlankTeX(Source,B,P); Position:=A;
end;

function ActiveTeXSource(const Source,Engine:string; const ShortVerbs:TSysCharSet; HeaderLength:Integer):string;
var Unclosed:TUnclosedTests;
  procedure Visit(First,After,Depth:Integer);
  var P,Q,A,B:Integer;
  begin
    if Depth>128 then Exit;
    P:=First;
    while P<After do begin
      if (P>HeaderLength) and (Source[P] in ShortVerbs) and SkipShortVerb(Source,P) then Continue;
      if Source[P]='%' then begin P:=TeXLineEnd(Source,P,After-1); Continue; end;
      if Source[P]<>'\' then begin Inc(P); Continue; end;
      Q:=P;
      if ReadTeXDefinition(Source,Q) or SkipTeXLiteral(Source,Q) then begin P:=Q; Continue; end;
      if ReadTeXConditional(Source,Engine,Q,A,B,nil,nil,cmUnspecified,@Unclosed,ShortVerbs) and (Q<=After) then begin
        BlankTeX(Result,P,A); BlankTeX(Result,B,Q); Visit(A,B,Depth+1); P:=Q;
      end else ReadTeXCommand(Source,P);
    end;
  end;
begin
  Result:=Source;
  if (Pos('\if',Source)=0) and (Pos('\unless',Source)=0) then Exit;
  Visit(1,Length(Source)+1,0);
end;
