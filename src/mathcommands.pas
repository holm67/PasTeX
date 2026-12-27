unit MathCommands;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils;
type TMathGridKind=(mgNone,mgAlign,mgGather,mgMatrix,mgSmallMatrix,mgArray,mgSubarray,mgCases);
const
  ToolboxSwitches='newbool providebool setbool booltrue boolfalse newtoggle providetoggle settoggle toggletrue togglefalse';
  ToolboxTests:array[1..3] of string=(
    'ifbool notbool iftoggle nottoggle ifboolexpr ifboolexpe ifstrempty ifblank notblank ifnumodd '+
    'ifltxcounter ifdefcounter ifcscounter ifdeflength ifcslength ifdefdimen ifcsdimen '+
    'ifdef ifundef ifdefempty ifdefvoid ifdefmacro ifdefparam ifdefprotected '+
    'ifcsdef ifcsundef ifcsempty ifcsvoid ifcsmacro ifcsparam ifcsprotected',
    'ifstrequal ifdefstring ifcsstring ifdefequal ifcsequal ifdefstrequal ifcsstrequal '+
    'ifnumequal ifnumless ifnumgreater ifdimequal ifdimless ifdimgreater',
    'ifnumcomp ifdimcomp');
  ExtensibleArrows='xrightarrow xleftarrow xleftrightarrow xRightarrow xLeftarrow '+
    'xLeftrightarrow xhookrightarrow xhookleftarrow xmapsto xrightharpoonup '+
    'xrightharpoondown xleftharpoonup xleftharpoondown xrightleftharpoons '+
    'xleftrightharpoons xlongequal xlongrightarrow xlongleftarrow '+
    'xlongleftrightarrow xLongrightarrow xLongleftarrow xLongleftrightarrow';
  CommonMathFunctions='sin cos tan cot sec csc arcsin arccos arctan sinh cosh tanh coth '+
    'log ln lg exp lim limsup liminf sup inf max min det gcd hom ker dim deg arg Pr';
  AMSFractions='dfrac tfrac binom dbinom tbinom cfrac genfrac';
  AMSStructures=AMSFractions+' substack';
  Matrices='matrix pmatrix bmatrix Bmatrix vmatrix Vmatrix';
  SmallMatrices='smallmatrix psmallmatrix bsmallmatrix Bsmallmatrix vsmallmatrix Vsmallmatrix';
  MathStructures='frac sqrt overline underline hat widehat tilde widetilde bar dot ddot vec acute grave breve check '+
    'underbrace overbrace mathrm mathit mathbf mathsf mathtt mathcal left int oint';
  ReallyWideHatDefinition='\providecommand{\reallywidehat}[1]{\mathpalette\PasTeXWideHat{#1}}'+#10+
    '\providecommand{\PasTeXWideHat}[2]{%'+#10+
    '  \begingroup\sbox0{$#1#2$}%'+#10+
    '  \mathord{\overset{\resizebox{\wd0}{0.45ex}{$\wedge$}}{#1#2}}%'+#10+
    '  \endgroup}'+#10;
function IsExtensibleMathArrow(const Command:string):Boolean;
function MathCommandPackages(const Command:string):string;
function MathGridKind(const Name:string):TMathGridKind;
procedure MathCommandNames(const Words:string; Dest:TStrings);
implementation
function MathGridKind(const Name:string):TMathGridKind;
var Base:string;
begin
  case Name of
    'aligned','alignedat','split':Exit(mgAlign);
    'gathered':Exit(mgGather);
    'array':Exit(mgArray);
    'subarray','crampedsubarray':Exit(mgSubarray);
    'cases','dcases','rcases','drcases','cases*','dcases*','rcases*','drcases*':Exit(mgCases);
  end;
  Result:=mgNone;
  if (Length(Name)<6) or (Length(Name)>13) then Exit;
  Base:=Name; if Base[Length(Base)]='*' then SetLength(Base,Length(Base)-1);
  if Pos(' '+Base+' ',' '+Matrices+' ')>0 then Result:=mgMatrix
  else if Pos(' '+Base+' ',' '+SmallMatrices+' ')>0 then Result:=mgSmallMatrix;
end;
function IsExtensibleMathArrow(const Command:string):Boolean;
begin Result:=(Command<>'') and (Pos(' '+Command+' ',' '+ExtensibleArrows+' ')>0); end;
function MathCommandPackages(const Command:string):string;
begin
  Result:='';
  if Command='reallywidehat' then Exit('amsmath,graphicx');
  if (Command<>'') and (Pos(' '+Command+' ',' '+AMSStructures+' ')>0) then Exit('amsmath');
  if not IsExtensibleMathArrow(Command) then Exit;
  if (Pos('xlong',Command)=1) or (Pos('xLong',Command)=1) then Exit('extarrows');
  if (Command='xrightarrow') or (Command='xleftarrow') then Exit('amsmath');
  Result:='mathtools';
end;
procedure MathCommandNames(const Words:string; Dest:TStrings);
var P,A:Integer;
begin
  P:=1;
  while P<=Length(Words) do begin
    while (P<=Length(Words)) and (Words[P]=' ') do Inc(P); A:=P;
    while (P<=Length(Words)) and (Words[P]<>' ') do Inc(P);
    if P>A then Dest.Add('\'+Copy(Words,A,P-A));
  end;
end;
end.
