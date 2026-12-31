unit CommandHints;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, TeXMacros;
function EnvironmentArguments(const Name:string):string;
function PictureArguments(const Name:string):string;
function SuggestedArgumentCount(const Command:string):Integer;
procedure CollectCommandHints(Base:TMacroRegistry; const BeforeCaret:string; MathMode:Boolean; Dest:TStringList; ScopeResult:TMacroRegistry=nil);
implementation
uses TeXInputs, SysUtils, MathCommands, MathModel, TeXFontData, TeXSectioning;
function EnvironmentArguments(const Name:string):string;
begin
  if (Name='tabular') or (MathGridKind(Name) in [mgArray,mgSubarray]) then Exit('{c}');
  if HasAlignmentCount(Name) then Exit('{1}');
  case Name of
    'tabular*':Result:='{\linewidth}{c}';
    'minipage':Result:='{\linewidth}';
    'multicols','multicols*':Result:='{2}';
    'thebibliography':Result:='{9}';
    'picture':Result:='(160,60)';
    else Result:='';
  end;
end;
function PictureArguments(const Name:string):string;
begin
  case Name of
    'put':Result:='(0,0){}';
    'multiput':Result:='(0,0)(10,0){5}{}';
    'line','vector':Result:='(1,0){}';
    'oval':Result:='(20,10)';
    'qbezier':Result:='(0,0)(40,60)(80,0)';
    'cbezier':Result:='(0,0)(30,60)(50,60)(80,0)';
    else Result:='';
  end;
end;
function SuggestedArgumentCount(const Command:string):Integer;
begin
  Result:=TextStyleArity(Command); if Result>=0 then Exit;
  if IsTextFormat(Command) or (SectionIndex(Command)>=0) then Exit(1);
  if IsTeXInputCommand(Command) then Exit(1+Ord(IsTeXImportCommand(Command)));
  case Command of
    'documentclass','usepackage','title','author','date','label','ref','pageref','cite',
    'circle','linethickness','shortstack':Result:=1;
    'setlength','addtolength':Result:=2;
    else Result:=MathArgumentCount(Command);
  end;
end;
procedure CollectCommandHints(Base:TMacroRegistry; const BeforeCaret:string; MathMode:Boolean; Dest:TStringList; ScopeResult:TMacroRegistry);
const BodyCommands='tableofcontents listoffigures listoftables maketitle';
var Scopes:TList; Scope:TMacroRegistry; Names:TStringList; Name,Command,Code,Source:string;
    Mode:TTeXConditionalMode; Unclosed:TUnclosedTests;
    Info:TMacroInfo; P,Q,A,I,DisplayDepth,PictureDepth,ColumnDepth:Integer; GlobalDefinition:Boolean; Assignment:TTeXRegisterAssignment;
  procedure LocalScope;
  begin
    if (Scopes.Count>1) and (Scopes.Last=Scopes[Scopes.Count-2]) then begin
      Scope:=Scope.Clone; Scopes[Scopes.Count-1]:=Scope;
    end;
  end;
  procedure LeaveScope;
  var Previous:TMacroRegistry;
  begin
    if Scopes.Count<=1 then Exit;
    if DisplayDepth=Scopes.Count then DisplayDepth:=0;
    if PictureDepth=Scopes.Count then PictureDepth:=0;
    if ColumnDepth=Scopes.Count then ColumnDepth:=0;
    Previous:=Scope; Scopes.Delete(Scopes.Count-1); Scope:=TMacroRegistry(Scopes.Last);
    if Previous<>Scope then Previous.Free;
  end;
  function Complete(const Definition:string):Boolean;
  var P,Depth:Integer;
  begin
    P:=1; Depth:=0;
    while P<=Length(Definition) do begin
      case Definition[P] of
        '\':begin ReadTeXCommand(Definition,P); Continue; end;
        '%':begin P:=TeXLineEnd(Definition,P); Continue; end;
        '{':Inc(Depth);
        '}':begin Dec(Depth); if Depth<0 then Exit(False); end;
      end;
      Inc(P);
    end;
    Result:=Depth=0;
  end;
begin
  Dest.Clear; Dest.CaseSensitive:=True; Dest.UseLocale:=False; Dest.Duplicates:=dupIgnore; Dest.Sorted:=True;
  Scopes:=TList.Create; Names:=TStringList.Create;
  try
    Scope:=Base.Clone; Scopes.Add(Scope); P:=1; Source:=BeforeCaret; DisplayDepth:=0; PictureDepth:=0; ColumnDepth:=0;
    if MathMode then Mode:=cmMath else Mode:=cmText;
    { Definitions later in the same paragraph must not leak into hints.
      Preserve local TeX groups without reparsing package sources per key. }
    while P<=Length(Source) do begin
      case Source[P] of
        '%':begin P:=TeXLineEnd(Source,P); Continue; end;
        '{':begin Scopes.Add(Scope); Inc(P); Continue; end;
        '}':begin LeaveScope; Inc(P); Continue; end;
        '\':begin
          A:=P; Q:=P;
          if SkipTeXLiteral(Source,Q) then begin P:=Q; Continue; end;
          if SelectTeXBranch(Source,P,Scope,Mode,@Unclosed) then Continue;
          if ReadTeXSwitch(Source,Q,Scope) then begin
            LocalScope; Scope.ApplyDefinition(Copy(Source,A,Q-A),Scopes); P:=Q; Continue;
          end;
          if ReadTeXRegisterAssignment(Source,Q,Assignment,Scope) then begin
            if not Assignment.Global then LocalScope;
            Scope.ApplyDefinition(Copy(Source,A,Q-A),Scopes); P:=Q; Continue;
          end;
          if ReadTeXDefinition(Source,Q) or ReadTeXTheoremDefinition(Source,Q) then begin
            Code:=Copy(Source,A,Q-A); P:=A; Command:=ReadTeXDefinitionCommand(Source,P,GlobalDefinition); P:=Q;
            if Complete(Code) and ((Copy(Code,Length(Code),1)='}') or (Copy(Code,Length(Code),1)=']') or (Command='let') or (Command='undef')) then begin
              if not GlobalDefinition then LocalScope;
              Scope.ApplyDefinition(Code,Scopes);
            end;
            Continue;
          end;
          Command:=ReadTeXCommand(Source,P);
          if (Command='begingroup') or (Command='bgroup') then Scopes.Add(Scope)
          else if (Command='endgroup') or (Command='egroup') then LeaveScope
          else if Command='begin' then begin
            Name:=ReadTeXGroup(Source,P,'{','}'); Scopes.Add(Scope);
            if Name='picture' then PictureDepth:=Scopes.Count;
            if (ColumnDepth=0) and ((Name='multicols') or (Name='multicols*')) then ColumnDepth:=Scopes.Count;
            if EquationKind(Name) in (GridEquations-[ekEqnarray]) then DisplayDepth:=Scopes.Count;
          end
          else if Command='end' then begin ReadTeXGroup(Source,P,'{','}'); LeaveScope; end
          else if IsTeXInputCommand(Command) or
            (Command='usepackage') or (Command='documentclass') then begin
            if IsTeXInputCommand(Command) then ReadTeXInput(Source,Command,P)
            else begin ReadTeXGroup(Source,P,'[',']'); ReadTeXGroup(Source,P,'{','}'); end;
            LocalScope; Scope.ApplyDefinitions(Copy(Source,A,P-A));
          end;
        end;
        else Inc(P);
      end;
    end;
    if MathMode then begin
      TeXCoreSymbolNames(Dest); MathCommandNames(MathStructures,Dest); MathCommandNames(CommonMathFunctions,Dest);
      if Scope.AMSMath then begin
        MathCommandNames(AMSStructures,Dest);
        if DisplayDepth=Scopes.Count then Dest.Add('\displaybreak');
      end;
    end else begin
      MathCommandNames(TextFormats+' '+CoreTextCommands,Dest);
      if ColumnDepth>0 then MathCommandNames('columnbreak newcolumn',Dest);
      if PictureDepth>0 then begin
        MathCommandNames('put multiput line vector circle oval qbezier dashbox makebox framebox '+
          'shortstack thinlines thicklines linethickness unitlength',Dest);
        if Scope.HasImport('pict2e.sty') then Dest.Add('\cbezier');
      end;
      if Scope.AMSMath then Dest.Add('\allowdisplaybreaks');
      for Name in SectionNames do if Scope.IsDefined(Name) then Dest.Add('\'+Name);
      MathCommandNames(BodyCommands,Names);
      for Name in Names do if Scope.Find(Copy(Name,2,MaxInt))<>nil then Dest.Add(Name);
      if Scope.HasImport('subfiles.sty') then MathCommandNames('subfile subfileinclude',Dest);
      if Scope.HasImport('import.sty') or Scope.HasImport('subfiles.sty') then
        MathCommandNames('import subimport inputfrom subinputfrom includefrom subincludefrom',Dest);
    end;
    if Scope.HasImport('ifthen.sty') then
      MathCommandNames('ifthenelse newboolean provideboolean setboolean',Dest);
    if Scope.HasImport('etoolbox.sty') then begin
      MathCommandNames(ToolboxSwitches,Dest);
      for Name in ToolboxTests do MathCommandNames(Name,Dest);
    end;
    if Scope.Presentation then begin
      MathCommandNames('only onslide uncover visible invisible alert structure alt temporal action pause',Dest);
      if not MathMode then MathCommandNames('frame frametitle framesubtitle titlepage maketitle column',Dest);
    end;
    Dest.Add('\begin'); Scope.Names(Names);
    for Name in Names do begin
      if (Pos('@',Name)>0) or (Pos(':',Name)>0) or (Pos('PasTeX',Name)>0) then Continue;
      Info:=Scope.Find(Copy(Name,2,MaxInt)); if (Info=nil) or Info.Undefined then Continue;
      { A name assembled by \csname may require several ordinary tokens. }
      if (Info.PackageSource='') and (Info.PreviewAdapter='') then begin
        P:=1; ReadTeXCommand(Name,P); if P<=Length(Name) then Continue;
      end;
      if Info.PreviewAdapter='mathbox' then begin if MathMode then Dest.Add(Name); end
      else if (Info.PackageSource='') or (Info.PreviewAdapter='phantom') or (Info.PreviewAdapter='measure') or
        (Info.PreviewAdapter='smash') or (Info.PreviewAdapter='overlap') or (Info.PreviewAdapter='strut') then Dest.Add(Name)
      else if MathMode and ((Info.SymbolClass<>'') or (Info.GlyphFont<>'') or (Info.GlyphPlan<>'') or
        (Info.NativeName<>'') or (MathArgumentCount(Copy(Name,2,MaxInt))>=0)) then Dest.Add(Name)
      else if ((Info.PreviewAdapter='units') or (Info.PreviewAdapter='derivative') or
        (Info.PreviewAdapter='symbol') or (Info.PreviewAdapter='diagbox')) or
        (not MathMode and ((Info.PreviewAdapter='url') or (Info.PreviewAdapter='link') or
          (Info.PreviewAdapter='box') or (Info.PreviewAdapter='space'))) then Dest.Add(Name)
      else if not MathMode and ((Name='\autoref') or (Name='\eqref') or (Name='\nameref') or
        (Name='\cref') or (Name='\printbibliography') or (Name='\subfile')) then Dest.Add(Name);
    end;
    { An explicit undefinition overrides even a built-in candidate. }
    for I:=Dest.Count-1 downto 0 do begin
      Info:=Scope.Find(Copy(Dest[I],2,MaxInt)); if (Info<>nil) and Info.Undefined then Dest.Delete(I);
    end;
    if ScopeResult<>nil then ScopeResult.Assign(Scope);
  finally
    for I:=Scopes.Count-1 downto 0 do if (I=0) or (Scopes[I]<>Scopes[I-1]) then TObject(Scopes[I]).Free;
    Names.Free; Scopes.Free;
  end;
end;
end.
