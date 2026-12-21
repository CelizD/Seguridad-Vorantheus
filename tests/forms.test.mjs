import {test} from "node:test";
import assert from "node:assert/strict";
import {validFormFields,validateFormAnswers} from "../src/forms.mjs";
const fields=[
 {key:"name",label:"Identificador",type:"text",required:true,min:2,max:8},
 {key:"notes",label:"Observaciones",type:"long_text",required:false,max:20},
 {key:"score",label:"Puntuación",type:"number",required:true,min:0,max:10},
 {key:"checked",label:"Revisado",type:"boolean",required:true},
 {key:"date",label:"Fecha",type:"date",required:true},
 {key:"result",label:"Resultado",type:"select",required:true,options:["Conforme","Observación"]},
];
const answers={name:"AB",notes:"Línea\n2",score:0,checked:false,date:"2024-02-29",result:"Conforme"};
test("valida los seis tipos y permite cero y false",()=>{assert.equal(validFormFields(fields),true);assert.equal(validateFormAnswers(fields,answers),true);assert.equal(validateFormAnswers(fields,{...answers,notes:undefined}),false);const {notes,...optional}=answers;assert.equal(validateFormAnswers(fields,optional),true);});
test("rechaza claves duplicadas, reservadas, tipos y propiedades inesperados",()=>{
 for(const schema of [[],[...fields,fields[0]],[{...fields[0],key:"constructor"}],[{...fields[0],key:"__proto__"}],[{...fields[0],label:"\n"}],[{...fields[0],type:"html"}],[{...fields[0],script:"x"}],[{...fields[0],required:"true"}],[{...fields[0],max:121}],[{...fields[0],min:9}],[{...fields[0],min:1.5}],[{...fields[2],max:1e10}],[{...fields[5],options:["A","A"]}],[{...fields[5],options:["A"]}],[{...fields[3],options:["A","B"]}]])assert.equal(validFormFields(schema),false);
});
test("rechaza valores alterados y fechas imposibles",()=>{
 for(const patch of [{name:" "},{name:"A"},{name:"123456789"},{score:"1"},{score:11},{score:NaN},{checked:"false"},{checked:null},{date:"2023-02-29"},{date:"2101-01-01"},{result:"Otro"},{extra:"x"},{notes:"\u0000"}])assert.equal(validateFormAnswers(fields,{...answers,...patch}),false);
 const {checked,...missing}=answers;assert.equal(validateFormAnswers(fields,missing),false);
});
