{ SPDX-License-Identifier: GPL-3.0-or-later }
function TMacroRegistry.ExpandDefinitionBody(const Body:string; out Expanded:string; IntegerOutput:PInteger):Boolean;
const MaxSize=65536; MaxReplacements=4096;
type
  TToken=record Text:string; Literal:Boolean; Start:Integer; end;
  TInput=record Source:string; Position:Integer; Literal,SingleToken:Boolean; end;
var Input:array[0..63] of TInput; Count,Replacements:Integer;
    Token:TToken; Failed,WordEnd:Boolean;
  procedure DiscardFinishedInput;
  begin
    while (Count>1) and (Input[Count-1].Position>Length(Input[Count-1].Source)) do begin
      Dec(Count); Input[Count].Source:='';
    end;
  end;
  procedure Push(const Source:string; Literal:Boolean=False; SingleToken:Boolean=False);
  begin
    if Source='' then Exit;
    DiscardFinishedInput;
    if (Count=Length(Input)) or (Length(Source)>MaxSize) then begin Failed:=True; Exit; end;
    Input[Count].Source:=Source; Input[Count].Position:=1; Input[Count].Literal:=Literal;
    Input[Count].SingleToken:=SingleToken; Inc(Count);
  end;
  function Next(out Item:TToken):Boolean;
  var Start:Integer;
  begin
    Result:=False;
    while not Failed do begin
      DiscardFinishedInput;
      if (Count=0) or (Input[Count-1].Position>Length(Input[Count-1].Source)) then Exit;
      with Input[Count-1] do begin
        Start:=Position;
        if SingleToken then begin Item.Text:=Source; Position:=Length(Source)+1; end
        else case Source[Position] of
          '%':begin
            Position:=TeXLineEnd(Source,Position);
            if Copy(Source,Position,2)=#13#10 then Inc(Position,2)
            else if Position<=Length(Source) then Inc(Position);
            Continue;
          end;
          '\':begin
            Item.Text:='\'+ReadTeXCommand(Source,Position);
            if EndsTeXControlWord(Item.Text) then SkipTeXSpace(Source,Position);
          end;
          ' ',#9,#10,#13:begin
            while (Position<=Length(Source)) and (Source[Position] in [' ',#9,#10,#13]) do Inc(Position);
            Item.Text:=' ';
          end;
          '#':begin
            Inc(Position);
            if (Position<=Length(Source)) and (Source[Position] in ['#','1'..'9']) then Inc(Position);
            Item.Text:=Copy(Source,Start,Position-Start);
          end;
          else begin
            Inc(Position);
            while (Position<=Length(Source)) and (Byte(Source[Position]) and $C0=$80) do Inc(Position);
            Item.Text:=Copy(Source,Start,Position-Start);
          end;
        end;
        Item.Literal:=Literal; Item.Start:=Start; Exit(True);
      end;
    end;
  end;
  procedure Append(var Text:string; const Value:string; var AfterWord:Boolean);
  var Separator:Boolean;
  begin
    if Value='' then Exit;
    Separator:=AfterWord and (Value[1] in ['a'..'z','A'..'Z','@']);
    if Length(Text)+Length(Value)+Ord(Separator)>MaxSize then begin Failed:=True; Exit; end;
    if Separator then Text:=Text+' ';
    Text:=Text+Value; AfterWord:=EndsTeXControlWord(Value);
  end;
  function Argument(RequireGroup:Boolean):string;
  var Item:TToken; Depth:Integer; AfterWord:Boolean;
  begin
    Result:='';
    repeat
      if not Next(Item) then begin Failed:=True; Exit; end;
    until Item.Text<>' ';
    if Item.Text<>'{' then begin Failed:=RequireGroup; Exit(Item.Text); end;
    Depth:=1; AfterWord:=False;
    while Next(Item) do begin
      if Item.Text='{' then Inc(Depth)
      else if Item.Text='}' then Dec(Depth);
      if Depth=0 then Exit;
      Append(Result,Item.Text,AfterWord);
    end;
    Failed:=True;
  end;
  function Expand(const Item:TToken; Depth:Integer):Boolean; forward;
  {$I texintegerexpansion.inc}
  function CounterText(Number:Integer; const Format:string):string;
  var Thousands:Integer; Digit:Char;
  begin
    Result:='';
    if ((Format='roman') or (Format='Roman')) and (Number>=4000) then begin
      Thousands:=Number div 1000;
      if Thousands>MaxSize then begin Failed:=True; Exit; end;
      if Format='roman' then Digit:='m' else Digit:='M';
      Result:=StringOfChar(Digit,Thousands)+FormatTeXCounter(Number mod 1000,Format);
    end else if ((Format='alph') or (Format='Alph')) and ((Number<0) or (Number>26)) then Failed:=True
    else Result:=FormatTeXCounter(Number,Format);
  end;
  function ReadRegisterText(const Name:string; Depth:Integer; out Value:string):Boolean;
  var Number:Integer; Amount:TTeXQuantity;
  begin
    Value:='';
    if (Name='the') or (Name='number') or (Name='romannumeral') then begin
      DiscardFinishedInput;
      if (Count>0) and ReadLengthOutput(Input[Count-1].Source,Input[Count-1].Position,Self,Amount) then begin
        if Name='the' then begin Value:=TeXQuantityText(Amount); Exit(True); end;
        Number:=Amount.Value;
      end else if not ReadInteger(Number,Depth+1,Name='the',False) then Exit(False);
      if Name='romannumeral' then Value:=CounterText(Number,'roman') else Value:=IntToStr(Number);
    end else if Name[1]='@' then begin
      if not ReadInteger(Number,Depth+1,False,False) then Exit(False);
      Value:=CounterText(Number,Copy(Name,2,MaxInt));
    end else begin
      if not IntegerValue('c@'+Trim(Argument(True)),Number) then Exit(False);
      Value:=CounterText(Number,Name);
    end;
    Result:=not Failed;
  end;
  function Expand(const Item:TToken; Depth:Integer):Boolean;
  var Info:TMacroInfo; Name,Replacement:string; First,Second:TToken;
      Arguments:TTeXArgumentValues; I,After,Selected,SelectedEnd:Integer;
  begin
    Result:=False;
    if Item.Literal or (Item.Text[1]<>'\') then Exit;
    Name:=Copy(Item.Text,2,MaxInt); Info:=Find(Name);
    if ((Name='csname') or (Name='@nameuse')) and UsesStandardDefinition(Info) then begin
      Inc(Replacements);
      if (Replacements>MaxReplacements) or (Depth>=Length(Input)) then begin Failed:=True; Exit; end;
      DiscardFinishedInput;
      with Input[Count-1] do Failed:=not ReadIndirectName(Source,Name,Position,Self,Replacement);
      { A constructed control sequence is one token even when it contains digits. }
      if not Failed then Push('\'+Replacement,False,True);
      Exit(True);
    end;
    if DefaultSectionOutput(Name) then begin Push(SectionOutput(Name),True); Exit(True); end;
    if RegisterOutputCommand(Name) and UsesStandardDefinition(Info) then begin
      if ReadRegisterText(Name,Depth,Replacement) then Push(Replacement,True) else Failed:=True;
      Exit(True);
    end;
    if ((Info=nil) or (Info.PackageSource<>'') or (Info.PreviewAdapter='condition')) and
      ((Copy(Name,1,2)='if') or (Name='unless') or (KernelTestKind(Name)<>ktNone)) then begin
      { Robust package tests survive expansion in an \edef. }
      case Name of
        'ifstrequal','ifdefstrequal','ifdefstring','ifcsstring','ifboolexpr':
          if HasImport('etoolbox.sty') then Exit;
      end;
      Inc(Replacements);
      if Replacements>MaxReplacements then begin Failed:=True; Exit; end;
      After:=Item.Start;
      if not ReadEngineConditional(Input[Count-1].Source,FEngine,After,Selected,SelectedEnd,Self) then begin
        Failed:=True; Exit;
      end;
      Replacement:=Copy(Input[Count-1].Source,Selected,SelectedEnd-Selected);
      Input[Count-1].Position:=After; Push(Replacement); Exit(True);
    end;
    if Info<>nil then begin
      if not Info.Expandable or Info.Undefined or Info.ProtectExpansion or not ProjectSource(Info.PackageSource) or
         (Info.PreviewName<>'') or (Info.OptionalFirst and (Info.Signature='')) then Exit;
    end else if (Name<>'noexpand') and (Name<>'unexpanded') and (Name<>'expandafter') then begin
      { Keep the original body if a primitive needs state outside this registry. }
      if (Name='string') or (Name='meaning') or (Name='detokenize') or
         (Name='expanded') or (Name='input') then Failed:=True;
      Exit;
    end;
    Inc(Replacements);
    if (Replacements>MaxReplacements) or (Depth>=Length(Input)) then begin Failed:=True; Exit; end;
    Result:=True;
    if Info<>nil then begin
      if Info.DelimitedArguments or (Info.Signature<>'') then begin
        DiscardFinishedInput;
        with Input[Count-1] do Failed:=not Info.ReadArguments(Source,Position,Arguments);
      end else for I:=1 to Info.ArgCount do Arguments[I]:=Argument(False);
      if not Failed then begin
        if SubstituteTeXParameters(ReplacementBody(Info),Slice(Arguments,Info.ArgCount),Replacement,MaxSize) then Push(Replacement)
        else Failed:=True;
      end;
    end else if Name='unexpanded' then Push(Argument(True),True)
    else if Name='noexpand' then begin
      if Next(First) then Push(First.Text,True) else Failed:=True;
    end else begin
      if not Next(First) or not Next(Second) then begin Failed:=True; Exit; end;
      if not Expand(Second,Depth+1) then Push(Second.Text,Second.Literal);
      Push(First.Text,First.Literal);
    end;
  end;
begin
  Count:=0; Replacements:=0; Expanded:=''; Failed:=False; WordEnd:=False;
  if IntegerOutput<>nil then begin
    Input[0].Source:=Body; Input[0].Position:=IntegerOutput^;
    Input[0].Literal:=False; Input[0].SingleToken:=False; Count:=1;
    if not Next(Token) then Exit(False);
    if DefaultSectionOutput(Copy(Token.Text,2,MaxInt)) then Expanded:=SectionOutput(Copy(Token.Text,2,MaxInt))
    else if not ReadRegisterText(Copy(Token.Text,2,MaxInt),0,Expanded) then Exit(False);
    DiscardFinishedInput;
    if (Count<>1) or (Length(Expanded)>MaxSize) then Exit(False);
    IntegerOutput^:=Input[0].Position; Exit(True);
  end;
  Push(Body);
  while Next(Token) do if not Expand(Token,0) then Append(Expanded,Token.Text,WordEnd);
  Result:=not Failed;
end;

function TMacroRegistry.ReadRegisterOutput(const Source:string; var Position:Integer; out Value:string):Boolean;
var Command:string; P:Integer;
begin
  P:=Position; Command:=ReadTeXCommand(Source,P); Value:='';
  Result:=(DefaultSectionOutput(Command) or (RegisterOutputCommand(Command) and UsesStandardDefinition(Find(Command)))) and
    ExpandDefinitionBody(Source,Value,@Position);
end;
