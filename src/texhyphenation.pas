unit TeXHyphenation;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
type
  THyphenPoints=array of Integer;
  THyphenException=record
    Word:string;
    Points:THyphenPoints;
  end;
  THyphenExceptions=array of THyphenException;
procedure SetHyphenation(var Rules:THyphenExceptions; const Text:string);
function ExplicitHyphens(const Text:string):THyphenPoints;
function TeXHyphenPoints(const WordText:string; LeftMin:Integer=2; RightMin:Integer=3;
  const Rules:THyphenExceptions=nil):THyphenPoints;
implementation
uses Classes, SysUtils, Math, TeXMacros, BundledTeX;
const MaxWord=128;
type
  TNode=record
    Child,Next,First:Integer;
    Letter:Char;
    Count:Byte;
  end;
  TWeight=record Position,Value:Byte; end;
var Nodes:array of TNode; Weights:array of TWeight;
    Roots:array[Char] of Integer; Lock:TRTLCriticalSection;
function Child(Node:Integer; Letter:Char):Integer; inline;
begin
  if Node=0 then Exit(Roots[Letter]);
  Result:=Nodes[Node].Child;
  while (Result<>0) and (Nodes[Result].Letter<>Letter) do Result:=Nodes[Result].Next;
end;

procedure LoadPatterns;
var Lines,Words:TStringList; Text,Pattern:string; P,I,Total,Used:Integer;
  procedure Add(const Key:string; Exception:Boolean);
  var I,J,N,K,Start:Integer;
    procedure Weight(Position,Value:Integer);
    begin
      if Used=Length(Weights) then SetLength(Weights,Used*2+32);
      Weights[Used].Position:=Position; Weights[Used].Value:=Value; Inc(Used);
    end;
  begin
    if Length(Key)>MaxWord then Exit;
    N:=0; J:=0; Start:=Used;
    for I:=1 to Length(Key) do
      if Key[I] in ['0'..'9'] then Weight(J,Ord(Key[I])-48)
      else if Exception and (Key[I]='-') and (Used>Start) then Weights[Used-1].Value:=11
      else begin
        K:=Child(N,Key[I]);
        if K=0 then begin
          if Total=Length(Nodes) then SetLength(Nodes,Total*2);
          K:=Total; Inc(Total); Nodes[K].Letter:=Key[I];
          if N=0 then Roots[Key[I]]:=K
          else begin Nodes[K].Next:=Nodes[N].Child; Nodes[N].Child:=K; end;
        end;
        N:=K; Inc(J);
        if Exception then Weight(J,10);
      end;
    Nodes[N].First:=Start; Nodes[N].Count:=Used-Start;
  end;
begin
  EnterCriticalSection(Lock);
  try
    if Nodes<>nil then Exit;
    SetLength(Nodes,1);
    Lines:=TStringList.Create; Words:=TStringList.Create;
    try
      if not LoadBundledText('hyphen.tex',Lines) then Exit;
      for I:=0 to Lines.Count-1 do begin
        P:=Pos('%',Lines[I]); if P>0 then Lines[I]:=Copy(Lines[I],1,P-1);
      end;
      Text:=Lines.Text; P:=Pos('\patterns',Text); if P=0 then Exit;
      Inc(P,Length('\patterns')); Words.DelimitedText:=ReadTeXGroup(Text,P,'{','}');
      Total:=1; Used:=0;
      for Pattern in Words do Add(Pattern,False);
      P:=Pos('\hyphenation',Text);
      if P>0 then begin
        Inc(P,Length('\hyphenation')); Words.DelimitedText:=ReadTeXGroup(Text,P,'{','}');
        { Whole-word exceptions override all pattern weights 0..9.
          Even 10 forbids a split and odd 11 permits an explicit split. }
        for Pattern in Words do Add('.'+Pattern+'.',True);
      end;
      SetLength(Nodes,Total); SetLength(Weights,Used);
    finally Words.Free; Lines.Free; end;
  finally LeaveCriticalSection(Lock); end;
end;

function RuleIndex(const Rules:THyphenExceptions; const Word:string):Integer;
var R,M:Integer;
begin
  Result:=0; R:=Length(Rules);
  while Result<R do begin
    M:=(Result+R) div 2;
    if Rules[M].Word<Word then Result:=M+1 else R:=M;
  end;
end;

procedure SetHyphenation(var Rules:THyphenExceptions; const Text:string);
var I,P,A,N:Integer; Rule:THyphenException; Valid:Boolean;
begin
  P:=1;
  { Registry snapshots share unmodified exception lists. }
  SetLength(Rules,Length(Rules));
  while P<=Length(Text) do begin
    SkipTeXSpace(Text,P); A:=P;
    while (P<=Length(Text)) and (Text[P]>' ') and (Text[P]<>'%') do Inc(P);
    if P=A then begin Inc(P); Continue; end;
    if P-A>MaxWord*2 then Continue;
    Rule:=Default(THyphenException); Valid:=True;
    for I:=A to P-1 do
      case Text[I] of
        'a'..'z','A'..'Z':Rule.Word:=Rule.Word+LowerCase(Text[I]);
        '-':begin
          N:=Length(Rule.Points);
          if (N>0) and (Rule.Points[N-1]=Length(Rule.Word)) then Continue;
          SetLength(Rule.Points,N+1); Rule.Points[N]:=Length(Rule.Word);
        end;
        else begin Valid:=False; Break; end;
      end;
    if not Valid or (Rule.Word='') then Continue;
    I:=RuleIndex(Rules,Rule.Word);
    if (I<Length(Rules)) and (Rules[I].Word=Rule.Word) then Rules[I]:=Rule
    else if Length(Rules)<4096 then Insert(Rule,Rules,I);
  end;
end;

function ExplicitHyphens(const Text:string):THyphenPoints;
var I,J,N:Integer;
begin
  { Keep dash ligatures intact. Offsets count source characters. }
  N:=0; J:=0; Result:=nil;
  for I:=1 to Length(Text)-1 do begin
    if (Ord(Text[I]) and $C0)<>$80 then Inc(J);
    if (Text[I]<>'-') or (Text[I+1]='-') or (J>High(Word)) then Continue;
    if N=Length(Result) then SetLength(Result,2*N+2);
    Result[N]:=J; Inc(N);
  end;
  SetLength(Result,N);
end;

function TeXHyphenPoints(const WordText:string; LeftMin,RightMin:Integer;
  const Rules:THyphenExceptions):THyphenPoints;
var Word:array[0..MaxWord+1] of Char; Scores:array[0..MaxWord+2] of Byte;
    I,J,N,K,P,Count,Last:Integer; Key:string;
begin
  Result:=nil; LeftMin:=EnsureRange(LeftMin,1,63); RightMin:=EnsureRange(RightMin,1,63);
  Last:=Length(WordText);
  if (Last<LeftMin+RightMin) or (Last>MaxWord) then Exit;
  while (Last>0) and (WordText[Last] in ['.',',',':','!','?',';',')',']','''','"']) do Dec(Last);
  if Last<LeftMin+RightMin then Exit;
  Word[0]:='.'; Word[Last+1]:='.';
  for I:=1 to Last do
    case WordText[I] of
      'a'..'z':Word[I]:=WordText[I];
      'A'..'Z':Word[I]:=Chr(Ord(WordText[I])+32);
      else Exit;
    end;
  if Rules<>nil then begin
    SetString(Key,@Word[1],Last); I:=RuleIndex(Rules,Key);
    if (I<Length(Rules)) and (Rules[I].Word=Key) then begin
      J:=0; N:=Length(Rules[I].Points);
      while (J<N) and (Rules[I].Points[J]<LeftMin) do Inc(J);
      while (N>J) and (Rules[I].Points[N-1]>Last-RightMin) do Dec(N);
      Exit(Copy(Rules[I].Points,J,N-J));
    end;
  end;
  LoadPatterns;
  FillChar(Scores,Last+3,0);
  for I:=0 to Last+1 do begin
    N:=0;
    for J:=I to Last+1 do begin
      N:=Child(N,Word[J]); if N=0 then Break;
      for K:=Nodes[N].First to Nodes[N].First+Nodes[N].Count-1 do begin
        P:=I+Weights[K].Position; Scores[P]:=Max(Scores[P],Weights[K].Value);
      end;
    end;
  end;
  Count:=0;
  for I:=LeftMin to Last-RightMin do if Odd(Scores[I+1]) then begin
    if Count=Length(Result) then SetLength(Result,Count*2+2);
    Result[Count]:=I; Inc(Count);
  end;
  SetLength(Result,Count);
end;
initialization
  InitCriticalSection(Lock);
finalization
  DoneCriticalSection(Lock);
end.
