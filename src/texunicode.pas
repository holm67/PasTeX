unit TeXUnicode;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
function NextUTF8CodePoint(const S:string; var Offset:Integer):Cardinal;
function HanIdeograph(Code:Cardinal):Boolean; inline;
function CTeXCodePoint(Code:Cardinal):Boolean; inline;
function CJKCodePoint(Code:Cardinal):Boolean;
function ContainsCJK(const Text:string):Boolean;
type TWordClass=(wcEnd,wcWord,wcGap,wcOther);

{ Offsets in the scanner are bytes. The editor stores caret stops as code points. }
function WordChar(const Text:string; Offset,Direction:Integer; out Next:Integer):TWordClass;
function FoldLetter(Code:Cardinal):Cardinal;
implementation
uses Character, UnicodeData;
function FoldLetter(Code:Cardinal):Cardinal;
begin
  if Code<128 then begin
    if (Code>=97) and (Code<=122) then Dec(Code,32);
    Exit(Code);
  end;
  if Code>$10FFFF then Exit(Code);
  Result:=Cardinal(GetProps(Code)^.SimpleUpperCase);
  if Result=0 then Result:=Code;
end;
function WordChar(const Text:string; Offset,Direction:Integer; out Next:Integer):TWordClass;
var P:Integer; Code:Cardinal;
begin
  P:=Offset+1;
  if Direction<0 then begin
    if Offset=0 then Exit(wcEnd);
    repeat Dec(P) until (P=1) or (Byte(Text[P]) and $C0<>$80);
    Next:=P-1;
  end else if Offset>=Length(Text) then Exit(wcEnd);
  Code:=NextUTF8CodePoint(Text,P);
  if Direction>0 then Next:=P-1;
  case Code of
    9..13,32:Exit(wcGap);
    48..57,65..90,95,97..122:Exit(wcWord);
  end;
  if (Code<128) or (Code>$10FFFF) then Exit(wcOther);
  case TUnicodeCategory(GetProps(Code)^.Category) of
    TUnicodeCategory.ucUppercaseLetter..TUnicodeCategory.ucDecimalNumber:Result:=wcWord;
    TUnicodeCategory.ucSpaceSeparator..TUnicodeCategory.ucParagraphSeparator:Result:=wcGap;
    else Result:=wcOther;
  end;
end;

function NextUTF8CodePoint(const S:string; var Offset:Integer):Cardinal;
var Count,I:Integer; B:Byte;
begin
  Result:=0; if (Offset<1) or (Offset>Length(S)) then Exit;
  B:=Byte(S[Offset]);
  Inc(Offset);
  case B of
    0..127:Exit(B);
    $C2..$DF:begin Count:=1; Result:=B and $1F; end;
    $E0..$EF:begin Count:=2; Result:=B and $0F; end;
    $F0..$F4:begin Count:=3; Result:=B and $07; end;
    else Exit($FFFD);
  end;
  if Offset+Count-1>Length(S) then Exit($FFFD);
  for I:=0 to Count-1 do begin
    B:=Byte(S[Offset+I]); if (B and $C0)<>$80 then Exit($FFFD);
    Result:=(Result shl 6) or (B and $3F);
  end;
  if ((Count=2) and (Result<$800)) or ((Count=3) and (Result<$10000)) or
     ((Result>=$D800) and (Result<=$DFFF)) or (Result>$10FFFF) then Exit($FFFD);
  Inc(Offset,Count);
end;
function HanIdeograph(Code:Cardinal):Boolean;
begin
  Result:=((Code>=$3400) and (Code<=$9FFF)) or ((Code>=$F900) and (Code<=$FAFF)) or
    ((Code>=$20000) and (Code<=$323AF));
end;
function CTeXCodePoint(Code:Cardinal):Boolean;
begin Result:=HanIdeograph(Code) or ((Code>=$2E80) and (Code<$3400)); end;
function CJKCodePoint(Code:Cardinal):Boolean;
begin
  Result:=CTeXCodePoint(Code) or ((Code>=$AC00) and (Code<=$D7AF)) or ((Code>=$FF00) and (Code<=$FFEF));
end;
function ContainsCJK(const Text:string):Boolean;
var P:Integer;
begin
  P:=1; Result:=False;
  while P<=Length(Text) do begin
    if Byte(Text[P])<$E2 then Inc(P)
    else if CJKCodePoint(NextUTF8CodePoint(Text,P)) then Exit(True);
  end;
end;
end.
